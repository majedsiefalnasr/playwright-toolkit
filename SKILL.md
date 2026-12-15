---
name: playwright-toolkit
description: Use when writing, fixing, speeding up, debugging, configuring, auditing or running Playwright tests (@playwright/test), setting up Playwright in CI, sharding, fixing slow or flaky suites, reviewing how a project uses Playwright, or when driving a browser with playwright-cli (snapshots, refs, tracing, request mocking, test generation). Triggers - "playwright", "audit playwright", "review our e2e setup", "e2e tests are slow", "flaky test", "CI takes too long", "playwright-cli", "page.waitForTimeout", "storageState", "--shard".
license: MIT
metadata:
  version: "0.1.0"
  verified-against: "@playwright/test CLI flags checked locally; playwright-cli 0.1.25"
---

# Playwright Toolkit

A router plus a few focused references. Read this file, then load **only** the
reference that matches the task. Each topic has one canonical answer in one place.

## Task router

| You are about to... | Read |
| --- | --- |
| Write or edit a test, locator, assertion, fixture | `references/writing-tests.md` |
| Make a suite faster, cut CI time, size workers, shard | `references/speed-and-ci.md` |
| Fix a failing or flaky test, read a trace | `references/debugging.md` |
| Use `playwright-cli` (explore a page, record, mock, trace, generate tests) | `references/cli-usage.md` |
| Create or review `playwright.config.ts` | `references/config-template.md` |
| **Audit** a project's Playwright usage (strengths, weaknesses, risks, plan) | `references/audit.md` (read-only; uses `scripts/audit-scan.sh`, `scripts/report-metrics.mjs`) |
| Judge speed, reliability or hardware use (CPU, memory, disk) against targets; decide workers, machine size, sharding | `references/benchmarks.md` (measure with `scripts/measure-resources.sh`) |

If the user says "slow", "CI takes forever" or "misusing Playwright", start with
`references/speed-and-ci.md` and follow its diagnosis order. Do not guess fixes
before measuring.

## Hard rules (apply to every Playwright task)

1. **Never use `page.waitForTimeout()`** to wait for the app. Wait on a condition
   (web-first assertion, `waitForURL`, `waitForResponse`). It is acceptable only
   for deliberate time simulation, and then prefer `page.clock`.
2. **Never use `waitUntil: 'networkidle'`** or `waitForLoadState('networkidle')`
   as a readiness signal. Assert on a visible element instead.
3. **Use web-first assertions** (`await expect(locator).toBeVisible()`), never
   `expect(await locator.isVisible()).toBe(true)`. The former retries, the latter
   does not.
4. **Locators by user-facing meaning first:** `getByRole` > `getByLabel` >
   `getByText` > `getByTestId`. CSS/XPath only as a last resort.
5. **Log in once, not per test.** Use a setup project that writes `storageState`
   (see `speed-and-ci.md`). Keep a few dedicated tests that exercise the real login UI.
6. **Every test is independent.** No test may rely on another test's data or
   order. If tests must share state, that is a design smell, not a reason to
   serialize the suite.
7. **Treat `workers` in CI as a measured decision, not a habit.** Playwright's CI
   guide recommends `1` for stability; that is a safe baseline but runs the suite
   serially. If the PR gate is over budget (see `references/benchmarks.md`), try
   `2`, then more, and keep the highest value that holds the flaky rate in the
   green band. Past one runner, shard. Never leave it at `1` out of habit, and
   never raise it without comparing flake rate before and after.
8. **Measure before optimizing.** Get per-test durations from the reporter first;
   fix the slowest files, not the ones you suspect.
9. **Mock what you do not own** (third-party APIs, payment, email, analytics) and
   block resources the test does not need. Do not mock the system under test.
10. **No raw `page.click('#id')` style selectors in new code.** Use locators; they
    auto-wait and survive re-renders.
11. **Keep traces on failures:** `trace: 'on-first-retry'` and
    `retries: 1` in CI. Do not record video/trace for every passing test.
12. **Commands that open a report must not hang the agent.** Run tests with
    `PLAYWRIGHT_HTML_OPEN=never` (or `--reporter=line`/`list`).

## Verify before you claim

- After any change to tests or config, run the **smallest relevant slice**
  (`npx playwright test path/to/file.spec.ts -g "name"`) and show the result.
- For a performance change, show before/after numbers from the same machine and
  the same command. "Should be faster" is not a result.
- After a flake fix, repeat: `npx playwright test <file> --repeat-each=20`
  (add `--workers=1` to rule out parallel interference, then without it to
  confirm under real conditions).
- Flags and versions drift. If a flag below is rejected, run
  `npx playwright test --help` and trust that over this document.

## What this skill deliberately does not cover

Visual regression, accessibility (axe), Electron, browser extensions, mobile
emulation, component testing. For those, use the official docs
(<https://playwright.dev/docs/intro>) or add a reference file here.

## Credits and sources

Written from the official Playwright documentation and first-hand practice.
Related community material worth reading (not copied here):
- <https://currents.dev/posts/how-to-speed-up-playwright-tests>
- <https://www.vierywahyu.com/journal/cutting-playwright-ci-execution-from-45-minutes-to-4-minutes>
- The MIT-licensed `playwright-best-practices` skill by currents.dev.
