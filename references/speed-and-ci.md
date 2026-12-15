# Speed and CI

One diagnosis order. Do the steps in sequence and stop when the suite is fast
enough. Each step says how to confirm the problem exists **before** changing anything.

## 0. Measure

```bash
PLAYWRIGHT_HTML_OPEN=never npx playwright test --reporter=list,json > /dev/null
```

Look at: total wall time, the 10 slowest tests, time spent in setup/login,
retries (a retried test costs double), and whether workers are idle. Use
`--reporter=json` output or the list reporter timings. Fix the slowest files first.

Also check what is *outside* the tests: dependency install, browser download,
app build, server start. In many CI runs these dwarf test time.

## 1. Authentication on every test

**Symptom:** each test starts at the login page, or `beforeEach` fills a login form.

**Fix:** a setup project logs in once and saves `storageState`; test projects
depend on it.

```ts
// playwright.config.ts (excerpt)
projects: [
  { name: 'setup', testMatch: /.*\.setup\.ts/ },
  {
    name: 'chromium',
    use: { ...devices['Desktop Chrome'], storageState: 'playwright/.auth/user.json' },
    dependencies: ['setup'],
  },
],
```

```ts
// auth.setup.ts
import { test as setup, expect } from '@playwright/test';
setup('authenticate', async ({ page }) => {
  await page.goto('/login');
  await page.getByLabel('Email').fill(process.env.E2E_USER!);
  await page.getByLabel('Password').fill(process.env.E2E_PASS!);
  await page.getByRole('button', { name: 'Sign in' }).click();
  await page.waitForURL('/dashboard');
  await page.context().storageState({ path: 'playwright/.auth/user.json' });
});
```

Rules: add `playwright/.auth/` to `.gitignore` (it holds live tokens). One setup
file per role. Regenerate when tokens expire. Keep a couple of tests that use the
real login UI so login itself stays covered. If the backend can mint a session,
log in via API in setup instead of the UI.

## 2. Parallelism and workers

**Symptom:** low CPU use during the run; a single worker; large files running serially.

- Set `fullyParallel: true` so tests within a file also run in parallel.
- Default workers locally is about half the logical cores. Playwright's CI guide
  and many scaffolds use `workers: process.env.CI ? 1 : undefined`: stable, but it
  serializes CI. Its parallelism guide shows `2` as an example. They are a starting
  point, not a verdict (see `benchmarks.md`, section 4).
- **Sizing rule (measure each step):** each worker is a full browser. Run the
  suite at 1, 2, then 4 (or `'50%'`), recording wall time, flaky rate and CPU. Keep
  the highest value where the flaky rate stays in the green band and CPU is below
  about 80%. Back off if you see OOM kills, timeouts that appear only under
  load, or more tests passing only on retry.
- Machines with 2 cores rarely benefit beyond 2 workers. If the run is CPU-bound
  and you need more speed, compare a bigger machine against sharding (every shard
  repeats setup, so total hardware use rises). Measure with
  `scripts/measure-resources.sh` and follow `benchmarks.md`, section 3.
- Shared backend data across workers causes collisions. Give each worker its own
  data using `testInfo.parallelIndex` (stable per worker slot) in a worker-scoped
  fixture, for example a per-worker user or tenant. `parallelIndex` restarts at 0
  in each shard, so include the shard number in unique names.
- Use `test.describe.configure({ mode: 'serial' })` only for a genuinely ordered
  flow, and keep those groups small.

## 3. Hard waits and slow navigation

**Symptom:** `waitForTimeout`, `networkidle`, or tests that sit idle.

- Replace fixed sleeps with web-first assertions or `waitForResponse`
  (register the wait **before** the action that triggers it).
- Navigation resolves on the `load` event by default. If the test only needs the
  DOM, `page.goto(url, { waitUntil: 'domcontentloaded' })` returns sooner. Then
  assert on the element you need. Do not apply this blindly where the test
  depends on late-loaded assets.
- Avoid repeated `page.goto` inside a test or loop; navigate with the UI or
  reuse state when the flow allows.

## 4. Network and rendering load

- Mock slow or third-party calls with `page.route` (or `context.route` for the
  whole context, set in a fixture).
- Abort resources the test does not assert on: analytics, ads, heavy images,
  video. Check `route.request().resourceType()`.
- Caution: do not block CSS or fonts unless you have confirmed it does not change
  layout, visibility checks or lazy loading in your app.
- Run headless in CI (the default). Headed mode is for local debugging only.

## 5. Fail fast and run less

- `--max-failures=N` (or `maxFailures` in config) stops a doomed run early in CI.
- `--only-changed` (git-based, optionally `--only-changed=<ref>`) runs tests
  affected by changes. Good for PR pipelines. Keep a full run on the main branch.
- `--last-failed` reruns only what failed last time (local iteration).
- Tag a fast smoke set (`{ tag: '@smoke' }`, run with `--grep @smoke`) for
  pre-merge checks.
- Retries: `retries: process.env.CI ? 1 : 0`. Many retries hide flakiness and
  inflate time.

## 6. Shard across machines

Only after steps 1 to 5. Sharding adds machines; it does not fix slow tests.

```yaml
# GitHub Actions excerpt
strategy:
  fail-fast: false
  matrix:
    shard: [1, 2, 3, 4]
steps:
  - run: npx playwright test --shard=${{ matrix.shard }}/4 --reporter=blob
  - uses: actions/upload-artifact@v4
    with: { name: blob-${{ matrix.shard }}, path: blob-report }
```

A final job downloads all `blob-*` artifacts into one folder and runs
`npx playwright merge-reports --reporter=html ./all-blob-reports`.

Shards are split by test (with `fullyParallel`) or by file (without), so
`fullyParallel: true` gives the most even split.

## 7. Setup overhead in CI

- Cache dependencies (`actions/setup-node` with `cache`).
- Do not cache browser binaries by default. The Playwright CI docs (checked
  against v1.63.0) say restoring the cache takes about as long as downloading, and
  Linux system dependencies cannot be cached. Measure before adding it; if you do,
  key it on the Playwright version. Run `npx playwright install --with-deps <browser>`
  only for the browsers you actually use.
- Install only the projects you run (`chromium` alone is much smaller than all three).
- Build the app once and share it as an artifact across shards instead of
  rebuilding in each job. Start it with `webServer`, and set
  `reuseExistingServer: !process.env.CI`.
- Consider the official Playwright Docker image to avoid installing system
  packages on every run.

## Anti-patterns checklist

| Smell | Why it is slow or brittle | Do instead |
| --- | --- | --- |
| UI login in `beforeEach` | N logins | `storageState` setup project |
| `workers: 1` in CI left unmeasured | serial run on spare cores | measure 2, then more; keep what holds flake rate |
| `waitForTimeout(3000)` | fixed delay on every run | wait on a condition |
| `networkidle` | never reliably idle, adds delay | assert on an element |
| Giant spec files | uneven shards, no parallelism | split, `fullyParallel` |
| Tests depending on order | forces serial mode | independent data per test |
| Trace/video always on | disk and CPU cost | `on-first-retry` |
| Rebuilding app per shard | duplicated minutes | build once, share artifact |
| Full suite on every PR | wasted runs | `--only-changed` + nightly full run |
