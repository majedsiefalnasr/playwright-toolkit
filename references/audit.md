# Auditing a Playwright Project

Use when asked to review, audit, assess or health-check how a project uses
Playwright. Output: an evidence-backed report of strengths, weaknesses, risks and
prioritized improvements. **Audit is read-only by default.** Do not edit the
project, install packages or change CI unless the user asks after the report.

## Scope questions (ask only if not obvious)

- Goal: speed, flakiness, maintainability, coverage, or "general health"?
- Is running the suite allowed (time, credentials, test environment)? If not, the
  audit is static only, and the report must say so.

## Procedure

1. **Orient.** Find configs, test dir, CI files, package scripts, Playwright
   version, number of projects/browsers. Read `playwright.config.*` in full.
2. **Static scan.** Run the read-only scanner from this skill:
   `bash <skill-dir>/scripts/audit-scan.sh <project-root>`
   Its counts are leads. Open the worst offenders and confirm before reporting.
   Also count real executions without running anything:
   `npx playwright test --list --reporter=json` (one entry per test per project),
   and compare that to what CI actually runs. Many projects x many tests can mean
   most of the matrix never runs in CI.
3. **Sample, don't skim.** Read at least: the 3 largest spec files, the 3 files
   with the most anti-pattern hits, any fixtures/page-object layer, the setup/auth
   file, and the CI workflow that runs Playwright.
4. **Measure (only if running is allowed).** Run once with
   `PLAYWRIGHT_HTML_OPEN=never npx playwright test --reporter=list,json`
   and record wall time, slowest tests, retries, failures, worker count. If it
   cannot run, say "not measured" instead of estimating.
   Then compute metrics from the JSON report:
   `npx playwright test --reporter=json > results.json` and
   `node <skill-dir>/scripts/report-metrics.mjs results.json --workers <N>`.
   For hardware footprint (CPU, memory, processes, disk), run the same command
   through `bash <skill-dir>/scripts/measure-resources.sh -- <command>`. It runs
   the tests, so only do it where running is allowed, and ideally at 1 worker and
   at the configured worker count to estimate per-worker memory and scaling.
5. **Score** each dimension below with evidence, and place the measured numbers
   in the green/amber/red bands of `references/benchmarks.md` (PR-gate time,
   flaky rate, parallel efficiency, setup share, CPU utilization, peak memory,
   scaling efficiency, disk and artifact size). Quote
   each number's evidence tier ([P] primary, [S] secondary, [H] heuristic) and do
   not present [H] bands as industry standards.
6. **Report** using the template at the end. Every finding cites `path:line` or a
   measured number.

## Dimensions and what to check

| Dimension | Healthy | Red flags |
| --- | --- | --- |
| **Config** | `fullyParallel`, `forbidOnly` in CI, `retries` 0 to 1, trace `on-first-retry`, `baseURL`, `webServer` with `reuseExistingServer` | `workers: 1` in CI **with spare cores and an over-budget gate** (not by itself), global timeouts inflated, video/trace always on, hard-coded URLs, no `forbidOnly` |
| **Speed** | auth via `storageState`, parallel, no hard waits, sharding when needed, browsers cached | UI login per test, `waitForTimeout`, `networkidle`, serial groups, rebuilt app per job, all browsers installed |
| **Reliability** | independent tests, unique data, mocked third parties, web-first assertions | order dependence, shared accounts across workers, `.only`/`.skip` left in, flake masked by many retries |
| **Locators** | role/label/text first, scoped chaining, test ids where needed | CSS/XPath dominant, deep chains, `nth()` everywhere, selectors tied to styling classes |
| **Assertions** | retrying matchers, assert outcomes, `expect.poll` for non-DOM | `expect(await x.isVisible())`, tests with no assertion, assert-on-click only |
| **Structure** | small focused specs, fixtures for setup, thin page objects, tags | giant files (a maintainability issue; they cap parallelism only when `fullyParallel` is off), page objects with hidden assertions or deep inheritance, copy-paste flows |
| **Data and isolation** | per-test or per-worker data, cleanup in teardown | shared seed mutated by tests, fixed ids, leftover data |
| **CI** | cached dependencies, blob + merge on shards, artifacts on failure, job timeout | no artifacts on failure, no dependency cache, same build in every shard, no timeout |
| **Debuggability** | traces on retry, readable test names, `test.step` in long flows | no trace artifacts, opaque names, screenshots only |
| **Security and hygiene** | `.auth` ignored, secrets from env, no real prod data | committed storage state, credentials in specs, tests hitting production |
| **Coverage and risk** | critical journeys covered, a smoke tag, login UI tested separately | critical flow untested, everything mocked so nothing real is exercised |

## Severity rubric

- **Critical:** leaks secrets or runs against production; suite cannot be trusted
  (always-passing tests, `.only` committed); CI broken or blocking.
- **High:** large measurable time loss (for example UI login in every test, or
  the PR gate over the red line in `benchmarks.md`); flaky rate in the red band;
  no failure artifacts in CI.
- **Medium:** maintainability or reliability debt that will grow (locator style,
  giant files, weak isolation).
- **Low:** polish and consistency.

Prefer fewer, well-evidenced findings over a long checklist dump. A finding the
scan flagged but you could not confirm goes under "Unverified leads".

## Report template

```markdown
# Playwright Audit: <project>
Date, Playwright version, scope (static only / static + measured run), commit.

## Summary
2 to 4 sentences: overall health, biggest risk, biggest quick win.

## Snapshot
Test count, spec files, projects/browsers, workers, CI duration (measured or "not measured").

## Strengths
- <what is done well> (evidence: path:line)

## Findings
| # | Severity | Area | Finding | Evidence | Fix | Effort |
| 1 | High | Speed | UI login in beforeEach | tests/*.spec.ts:12 (84 files) | setup project + storageState | M |

## Prioritized plan
1. Quick wins (under a day)  2. Next sprint  3. Structural

## Unverified leads
Scan hits not confirmed, and why.

## What was not checked
Anything skipped (no run, no CI access, areas not read). Be explicit.
```

## Rules for the auditor

- Evidence or it did not happen: no finding without a path, line or number.
- Separate **fact** (seen in code) from **inference** (likely cause) and **estimate**
  (projected gain). Label estimates and show the assumption.
- Do not recommend sharding before the cheaper fixes in `speed-and-ci.md`.
- Do not recommend rewriting everything. Propose the smallest change per finding.
- Mention strengths honestly; an audit that only lists faults is not trusted.
- After the report, offer the fixes as a separate step and ask before changing
  files, CI or shared config.
