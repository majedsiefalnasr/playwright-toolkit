# Debugging Failing and Flaky Tests

## Triage first

1. Read the error and the failing line. Timeout on a locator? Strict-mode
   violation (matched many elements)? Assertion mismatch? Navigation error?
2. Reproduce on the smallest scope:
   `npx playwright test path/file.spec.ts -g "test name" --reporter=list`
3. Decide: **real bug in the app**, **bad locator/assertion**, or **flake**
   (passes sometimes). Do not "fix" a real bug by loosening the test.

## Get evidence

- Trace: run with `--trace=on` once, then
  `npx playwright show-trace test-results/<test>/trace.zip`. The timeline shows
  each action, the DOM at that moment, network and console.
- Local interactive: `--ui` (watch mode with time travel) or `--debug`.
- From CI: download the report/trace artifact; with `trace: 'on-first-retry'` the
  retry run carries the trace.
- Headless-only failures: compare viewport, timezone, locale and fonts; CI
  machines are slower, so timing assumptions break first.

## Flake checklist (check in this order)

| Cause | Tell-tale | Fix |
| --- | --- | --- |
| Missing wait on a condition | passes with `slowMo`, fails fast | web-first assertion or `waitForResponse` |
| Race: acted before the app was ready | click did nothing | assert the element is enabled/visible first |
| Shared data between tests/workers | fails only in full run | unique data per test/worker |
| Order dependence | fails when run alone | make the test self-contained |
| Animation/transition | element moves during click | assert stable state; `reducedMotion: 'reduce'` in config |
| Time-based logic | fails near midnight/month-end | `page.clock` to control time |
| Third-party/network | intermittent external errors | mock the dependency |
| Resource starvation | fails only with many workers | lower workers, find the heavy test |
| Auth state expired | 401s mid-run | regenerate `storageState` |

Prove a fix: `npx playwright test <file> --repeat-each=20` with and without
`--workers=1`. A fix that was not repeated is a guess.

## Debugging with an agent and playwright-cli

When a test fails and you need to inspect the live page, run it paused and attach:

```bash
PLAYWRIGHT_HTML_OPEN=never npx playwright test <file> --debug=cli
# run in the background; wait for the printed "Debugging Instructions" and session name
playwright-cli attach <session-name>
```

Keep the test process alive while exploring, then stop it. Actions performed
through `playwright-cli` print equivalent Playwright code you can adapt into the
test. This mode is version-dependent; if `--debug=cli` is rejected, use
`--debug` or `--ui` and the trace viewer instead.

## Do not

- Add `retries` to make a flake invisible. Use retries only as a safety net after
  the root cause is understood or while it is tracked.
- Add `waitForTimeout` "just to see". It frequently ends up committed.
