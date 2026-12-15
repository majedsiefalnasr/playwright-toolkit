# playwright-toolkit

An agent skill for writing, speeding up, debugging and auditing
[Playwright](https://playwright.dev) test suites, and for driving a browser with
`playwright-cli`. It works with agents that load `SKILL.md` skills (for example
Claude Code).

## What it covers

- **Writing tests:** locators, web-first assertions, fixtures, isolation.
- **Speed and CI:** a measure-first diagnosis order (auth reuse, workers, waits,
  network, fail-fast, sharding, CI setup).
- **Debugging flaky tests:** a triage checklist and `playwright-cli` debugging.
- **`playwright-cli` usage:** explore, record, mock, trace, generate tests.
- **Audit:** a read-only review of a project's Playwright usage, with a report
  template, severity rubric and benchmark bands.

Each benchmark number is tagged with its evidence: `[P]` primary source,
`[S]` secondary source, `[H]` heuristic. Treat `[H]` values as starting points.

## Install

Copy this folder into your agent's skills directory, for example:

```bash
git clone <this-repo-url> ~/.claude/skills/playwright-toolkit
```

## Layout

```
SKILL.md                 router and hard rules
references/              one file per task area (load only what you need)
scripts/audit-scan.sh    read-only static scan of a project
scripts/report-metrics.mjs   metrics from a Playwright JSON report
scripts/measure-resources.sh runs a command and reports CPU, memory, disk
```

`measure-resources.sh` runs the command you give it. Use it only where running
the tests is allowed. The other scripts only read.

## Status

Draft (0.1.0). Verified against the `@playwright/test` CLI flags and
`playwright-cli` 0.1.25 on macOS. Not yet validated on Linux or across many
projects. Issues and corrections are welcome.

## Credits

Written from the official Playwright documentation. Related material worth
reading (not copied here):

- <https://currents.dev/posts/how-to-speed-up-playwright-tests>
- <https://www.vierywahyu.com/journal/cutting-playwright-ci-execution-from-45-minutes-to-4-minutes>
- The MIT-licensed `playwright-best-practices` skill by currents.dev.

## License

MIT. See `LICENSE`.
