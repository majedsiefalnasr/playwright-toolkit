# Config Template

A baseline `playwright.config.ts` that follows the rules in `SKILL.md`. Adapt;
do not paste blindly. Tune `workers` by measuring (see `speed-and-ci.md`).

```ts
import { defineConfig, devices } from '@playwright/test';

const isCI = !!process.env.CI;

export default defineConfig({
  testDir: './e2e',
  fullyParallel: true,
  forbidOnly: isCI,                    // fail CI if test.only is committed
  retries: isCI ? 1 : 0,
  workers: isCI ? 2 : undefined,       // starting point (the official docs use 1 or 2 on CI); measure, then raise
  maxFailures: isCI ? 10 : undefined,  // stop a doomed run early
  reporter: isCI
    ? [['blob'], ['github']]           // blob enables shard merging
    : [['list'], ['html', { open: 'never' }]],

  use: {
    baseURL: process.env.BASE_URL ?? 'http://localhost:3000',
    trace: 'on-first-retry',
    screenshot: 'only-on-failure',
    video: 'off',
  },

  projects: [
    { name: 'setup', testMatch: /.*\.setup\.ts/ },
    {
      name: 'chromium',
      use: { ...devices['Desktop Chrome'], storageState: 'playwright/.auth/user.json' },
      dependencies: ['setup'],
    },
  ],

  webServer: {
    command: 'npm run start',
    url: 'http://localhost:3000',
    reuseExistingServer: !isCI,
    timeout: 120_000,
  },
});
```

Notes:
- `reporter` with `blob` is for sharded CI; merge with
  `npx playwright merge-reports --reporter=html <dir>`. For a single-machine CI
  run, use `html` or `list` directly.
- Add `playwright/.auth/` and `test-results/`, `playwright-report/`, `blob-report/`
  to `.gitignore`.
- Add more browsers as extra projects only when you need cross-browser coverage;
  each one multiplies run time.
- Per-test timeout defaults to 30 s. Raise it per test with `test.slow()` rather
  than globally.
