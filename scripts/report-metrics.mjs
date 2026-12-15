#!/usr/bin/env node
// Read-only: computes suite metrics from a Playwright JSON report.
// Usage: node report-metrics.mjs <results.json> [--workers N]
// Produce the input with: npx playwright test --reporter=json > results.json
//   (or PLAYWRIGHT_JSON_OUTPUT_NAME=results.json with the json reporter)
// Metrics are descriptive; compare them to references/benchmarks.md.
import { readFileSync } from 'node:fs';

const args = process.argv.slice(2);
const file = args.find((a) => !a.startsWith('--'));
const wIdx = args.indexOf('--workers');
const workersArg = wIdx >= 0 ? Number(args[wIdx + 1]) : undefined;
if (!file) { console.error('usage: report-metrics.mjs <results.json> [--workers N]'); process.exit(2); }

let report;
try { report = JSON.parse(readFileSync(file, 'utf8')); }
catch (e) { console.error(`cannot read JSON report: ${e.message}`); process.exit(2); }

const tests = [];
(function walk(suite, file0) {
  const f = suite.file ?? file0;
  for (const spec of suite.specs ?? []) {
    for (const t of spec.tests ?? []) {
      const results = t.results ?? [];
      tests.push({
        title: `${f ?? ''} > ${spec.title}`,
        status: t.status,                       // expected | unexpected | flaky | skipped
        attempts: results.length,
        // duration of every attempt counts as worker time
        workerMs: results.reduce((s, r) => s + (r.duration ?? 0), 0),
        // duration of the final attempt is what the user perceives as "the test"
        lastMs: results.length ? (results[results.length - 1].duration ?? 0) : 0,
      });
    }
  }
  for (const s of suite.suites ?? []) walk(s, f);
})({ suites: report.suites ?? [] });

const ran = tests.filter((t) => t.status !== 'skipped' && t.attempts > 0);
if (ran.length === 0) { console.error('no executed tests found in report'); process.exit(1); }

const q = (arr, p) => { const s = [...arr].sort((a, b) => a - b); return s[Math.min(s.length - 1, Math.floor(p * s.length))]; };
const sec = (ms) => (ms / 1000).toFixed(1) + 's';

const wallMs = report.stats?.duration ?? 0;
const workers = workersArg ?? report.config?.metadata?.actualWorkers ?? report.config?.workers;
const sumWorkerMs = ran.reduce((s, t) => s + t.workerMs, 0);
const lastMs = ran.map((t) => t.lastMs);
const attempts = ran.reduce((s, t) => s + t.attempts, 0);
const retriedPass = ran.filter((t) => t.status === 'flaky').length;
const failed = ran.filter((t) => t.status === 'unexpected').length;
const skipped = tests.length - ran.length;

console.log('## Suite metrics');
console.log(`tests executed:        ${ran.length} (skipped ${skipped})`);
console.log(`wall time:             ${wallMs ? (wallMs / 60000).toFixed(2) + ' min' : 'unknown'}`);
console.log(`workers:               ${workers ?? 'unknown (pass --workers N)'}`);
console.log(`median test duration:  ${sec(q(lastMs, 0.5))}`);
console.log(`p90 test duration:     ${sec(q(lastMs, 0.9))}`);
console.log(`tests over 30s:        ${lastMs.filter((m) => m > 30000).length}`);
if (wallMs && Number.isFinite(workers) && workers > 0) {
  const eff = sumWorkerMs / (wallMs * workers);
  console.log(`parallel efficiency:   ${(eff * 100).toFixed(0)}%   (sum of attempt time / (wall x workers); approximate)`);
} else {
  console.log('parallel efficiency:   not computed (needs wall time and worker count)');
}
console.log(`failed:                ${failed}`);
console.log(`passed only on retry:  ${retriedPass}  (${((retriedPass / ran.length) * 100).toFixed(1)}% of tests)`);
console.log(`extra attempts:        ${attempts - ran.length}  (${((1 - ran.length / attempts) * 100).toFixed(1)}% of attempts were retries)`);
console.log(`runner time in tests:  ${(sumWorkerMs / 60000).toFixed(2)} worker-min`);

console.log('\n## Slowest 10 (final attempt)');
[...ran].sort((a, b) => b.lastMs - a.lastMs).slice(0, 10)
  .forEach((t) => console.log(`${sec(t.lastMs).padStart(8)}  ${t.title}`));

const byFile = new Map();
for (const t of ran) { const k = t.title.split(' > ')[0]; byFile.set(k, (byFile.get(k) ?? 0) + t.workerMs); }
console.log('\n## Heaviest files (share of total worker time)');
[...byFile].sort((a, b) => b[1] - a[1]).slice(0, 5)
  .forEach(([k, ms]) => console.log(`${((ms / sumWorkerMs) * 100).toFixed(0).padStart(4)}%  ${k}`));

if (retriedPass) {
  console.log('\n## Passed only on retry (flaky candidates)');
  ran.filter((t) => t.status === 'flaky').slice(0, 15).forEach((t) => console.log(`  ${t.title}`));
}
console.log('\nNote: flaky RATE over time needs several CI runs; one report is a snapshot.');
