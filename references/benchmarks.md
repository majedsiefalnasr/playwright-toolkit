# Benchmarks and Criteria

Targets for judging a Playwright suite on **speed, developer experience and the
hardware resources it consumes** (CPU, memory, disk, processes on the machine or
server that runs the tests). Every number carries an evidence tier. Do not present
a heuristic as if it were a standard.

- **[P] Primary source**, read in full text by the author of this skill on
  2026-12-15. Re-check the live page before quoting it in a report.
- **[S] Secondary**, seen only in search-result summaries or community posts; not
  confirmed in official page text.
- **[H] Heuristic**, the skill author's rule of thumb. Adjust to the team.

## 1. Speed and developer feedback

| Criterion | Target | Tier | Notes |
| --- | --- | --- | --- |
| Time from push to automated-test feedback | "a few minutes", upper limit about **10 min** | [P] DORA, Continuous Integration capability | DORA says to improve test efficiency, add compute to run in parallel, or split long-running tests into a separate later stage. |
| Developer can get test feedback locally and in CI | **under 10 min** in both | [P] DORA, Test Automation capability | |
| Green band for the PR gate | median wall time **at most 5 min** | [H] | Amber 5 to 10, red over 10. |
| Full suite on main or nightly | no hard limit; keep the PR gate under the line above and move slow tests out of it | [P] DORA (separate stage) + [H] | |
| Median single-test duration | at most 10 s (amber to 30 s) | [H] | The default per-test timeout is 30 s, so tests near it are one slow run away from failing. |
| Share of the CI job that is not test execution (install, build, browser download, server start) | at most 25% | [H] | Amber to 50%. Above 50% means fix the pipeline, not the tests. |
| Parallel efficiency = sum of test durations / (wall time x workers) | at least 70% | [H] | Below about 40% suggests idle workers, one huge file, or serial groups. |

## 2. Reliability

| Criterion | Target | Tier | Notes |
| --- | --- | --- | --- |
| Tolerance for flaky tests | **none tolerated**; a passing run must mean "releasable" | [P] DORA, Test Automation | DORA also says a small reliable suite beats a large one nobody trusts. |
| Flaky rate = runs that failed then passed on retry / all test runs, over at least 20 CI runs | green under 1%, amber 1 to 3%, red over 3% | [H] | For scale: Google reported about 1.5% of its test runs flaky, rising with test size (about 0.5% small, 1.6% medium, 14% large) [S]. Browser E2E tests are the large class. |
| `retries` setting | 0 locally, at most 1 in CI | [H] | Retries re-run the whole test, so they also add CPU and memory load. Report tests that passed only on retry. |
| Quarantine | flaky tests tagged and tracked with an owner, not silently skipped | [H] | A bridge, not a state. |

## 3. Hardware resource footprint

The question: how much of the machine does the suite use, and does it leave
enough headroom to stay reliable? Measure with
`scripts/measure-resources.sh -- <test command>` (runs the command; only where
running tests is allowed). It reports peak memory, CPU utilization, process count
and artifact disk use.

### Why this matters

Each Playwright worker drives its own browser, so concurrency multiplies CPU and
memory use (currents.dev: "each worker launches a full browser instance" and too
much concurrency causes CPU contention, memory pressure or out-of-memory
failures [S]). Playwright's default is about half the logical CPU cores
(Microsoft Learn summary [S]), and guides report timeouts and flakiness when
workers exceed cores [S]. A starved machine produces **flaky tests, not just slow
ones**, which is why resources are part of reliability.

### Criteria

| Resource | Target | Tier | How to measure / notes |
| --- | --- | --- | --- |
| Workers vs cores | workers at most logical CPUs; start at 1 or 2 and raise stepwise | [S] + [H] | No official CPU-per-worker ratio exists; the advice is to measure wall time, CPU, memory and flake rate at each step. |
| Avg CPU utilization during the test phase | 60 to 85% | [H] | Under 40% means idle capacity (raise workers, fix serial groups). Sustained over 90% together with timeouts or more retries means saturation (lower workers). |
| Scaling efficiency = speedup / workers | at least 60% per added worker; stop when the next worker adds under about 20% speedup | [H] | One benchmark on an 8-core Mac saw 8 workers about 5.2x faster, not 8x [S]. Expect diminishing returns. |
| Peak memory (sum of process RSS) | at most 70% of machine RAM; no swap; no OOM kills | [H] | The script's sum double-counts shared pages (upper bound). Per-worker memory is not published anywhere official: estimate `(peak with N workers - peak with 1) / (N - 1)` and record it. |
| Memory growth over the run | flat or slowly rising | [H] | Steady growth in long single-worker runs suggests leaked pages/contexts (kept open, huge traces). |
| Headroom for the app under test | leave at least 1 core and enough RAM for the app server and DB when they run on the same machine | [H] | Measure the app's own footprint the same way. |
| Browser process count | about workers x (browser processes per worker); no orphans after the run | [H] | Zombie or leftover browsers after a run point to crashes or missing process cleanup. |
| Docker container flags | `--ipc=host` and `--init` | [P] Playwright Docker docs | Without `--ipc=host` Chromium can run out of memory and crash; `--init` avoids zombie processes (PID 1 handling). |
| Browsers installed | only the ones the projects use | [H] | Each extra browser adds download time and disk, and each extra project multiplies the executions (cross-browser x3 means roughly 3x the load). |
| Disk: browser cache | install only needed browsers; do not add a browser cache unless measured to help | [P] Playwright CI docs v1.63.0 | The docs say cache restore time is comparable to download time. Size varies by browser count; measure it. |
| Disk: run artifacts (`test-results`, `playwright-report`, `blob-report`) | small on green runs; traces/videos only on failure or first retry | [H] | `trace: 'on'`, `video: 'on'` for every test costs CPU during the run and disk after it. |
| Artifact retention in CI | short; upload on failure | [H] | Keeps runner and storage use bounded. |

### How to decide between the levers

Order by resource efficiency, cheapest first:

1. **Reduce work:** auth reuse, no hard waits, mocking, blocking unneeded resources,
   `--only-changed`. Fewer actions and fewer retries mean less CPU and memory for
   the same coverage.
2. **Use idle capacity on the same machine:** raise workers stepwise while CPU is
   below the saturation line and flake rate stays green.
3. **Bigger machine:** when one worker per core is already saturated and the suite
   scales (check scaling efficiency). If it does not scale, extra cores sit idle.
4. **More machines (sharding):** wall time drops, but total hardware use rises
   because every shard repeats install, browser setup and app build:
   `total machine-time ~ shards x (setup + test time / shards)`. Reduce per-shard
   setup first (cached dependencies, build once and share the artifact).

### Reading a measurement

- CPU-bound and saturated: fewer workers, or a larger machine, or less work per test.
- Memory near the limit: fewer workers, close pages/contexts, lighten traces and
  video, check for leaked contexts.
- Low CPU and low memory but slow: waiting, not computing. Look for hard waits,
  slow backend, serial groups, or one giant file.

## 4. Parallelism and workers (documented tension)

Playwright's own pages disagree, so state the trade-off instead of one rule [P]:

- The CI guide recommends `workers: 1` in CI "to prioritize stability and
  reproducibility" (each test gets the full system resources), allows parallel
  tests on a powerful self-hosted CI, and points to sharding for wider
  parallelization.
- The parallelism guide's example uses `workers: process.env.CI ? 2 : undefined`
  with the comment "Limit the number of workers on CI, use default locally".

How to apply: `workers: 1` is the stable baseline but serializes the suite. If the
PR gate is over budget and the machine has spare cores and memory, measure 2, then
more (section 3), and keep the highest value that holds the flaky rate in the
green band. Beyond one machine, shard. See `speed-and-ci.md`.

## 5. Suite health and maintainability [H]

| Criterion | Target |
| --- | --- |
| Spec file size | under about 300 lines; a few huge files cap parallelism |
| Hard waits (`waitForTimeout`) | 0 |
| `networkidle` as a readiness signal | 0 |
| Committed `.only` | 0 (use `forbidOnly` in CI) |
| Committed auth state or secrets | 0 |
| Skipped/fixme tests | each has a reason and an owner; share of suite under 5% |
| Critical user journeys covered by at least one real (not fully mocked) test | 100% of the list the team defines |

## 6. How to use these in an audit

1. Compute test metrics (`scripts/report-metrics.mjs` on a JSON report) and, when
   running is allowed, resource metrics (`scripts/measure-resources.sh`). Use CI
   history for flaky rate over time.
2. Place each metric in its band. Report the band, the number and the tier.
3. For red items, link the fix in `speed-and-ci.md` or `debugging.md`.
4. Propose fixes in the order of section 3 (least resource use first), not in order of effort.

## Sources

- DORA, Continuous Integration: <https://dora.dev/capabilities/continuous-integration/>
- DORA, Test Automation: <https://dora.dev/capabilities/test-automation/>
- Playwright, Continuous Integration: <https://playwright.dev/docs/ci>
- Playwright, Parallelism: <https://playwright.dev/docs/test-parallel>
- Playwright, Docker: <https://playwright.dev/docs/docker>
- Microsoft Learn, determine the optimal test suite configuration [S]: <https://learn.microsoft.com/en-in/azure/playwright-testing/concept-determine-optimal-configuration>
- currents.dev, how to speed up Playwright tests [S]: <https://currents.dev/posts/how-to-speed-up-playwright-tests>
- Google Testing Blog, Flaky Tests at Google and How We Mitigate Them (2016) and Where do our flaky tests come from? (2017) [S]
