# Writing Tests

## Locators

Order of preference: `getByRole` (with `name`), `getByLabel`, `getByPlaceholder`,
`getByText`, `getByTestId`. Scope with chaining instead of long selectors:

```ts
const row = page.getByRole('row', { name: 'Invoice 1042' });
await row.getByRole('button', { name: 'Download' }).click();
```

If a role/label locator is ambiguous, narrow the scope. Do not reach for
`.first()` or `nth()` unless order is the thing under test. Add `data-testid`
only where no accessible name exists, and suggest adding accessible names to the app
first (it also helps real users).

Use `playwright-cli generate-locator <ref>` (see `cli-usage.md`) to get a
candidate, then rewrite it into the preferred form if it came out as CSS.

## Assertions and waiting

```ts
await expect(page.getByRole('status')).toHaveText('Saved');   // retries until timeout
await expect(page).toHaveURL(/\/orders\/\d+/);
await expect.poll(() => api.orderStatus(id)).toBe('paid');    // poll non-DOM values
await expect(async () => { /* multi-step check */ }).toPass(); // retry a block
```

- Never assert on a snapshot of state you just read with `await locator.textContent()`.
  Use the retrying matcher.
- Wait for a response by registering first, then acting:

```ts
const resp = page.waitForResponse(r => r.url().includes('/api/orders') && r.ok());
await page.getByRole('button', { name: 'Place order' }).click();
await resp;
```

- Default test timeout is 30 s and `expect` timeout is 5 s. If a step genuinely
  needs longer, raise that one assertion (`{ timeout: 15_000 }`) or mark the test
  `test.slow()`. Do not raise global timeouts to hide a slow app.

## Test structure

- One behavior per test; name it as a sentence of what the user can do.
- Arrange state through the API or fixtures, not by clicking through unrelated UI.
- Use `test.step()` to label long flows so traces read clearly.
- Shared setup and data go in **fixtures** (`test.extend`), not in module-level
  mutable variables. Use worker-scoped fixtures for expensive things (a seeded
  tenant) and test-scoped fixtures for per-test cleanup.
- Page objects are optional. If used, keep them thin: locators and intent-level
  actions (`checkout.pay()`), **no assertions hidden inside**, no inheritance trees.
  Often a fixture that returns helper functions is enough.
- Tag with `test('...', { tag: '@smoke' }, async ...)` and filter with `--grep`.
- Skip with a reason: `test.skip(cond, 'why')`, `test.fixme(...)`. Never leave
  silent commented-out tests.

## Data and isolation

- Each test creates the data it needs, with unique names (`crypto.randomUUID()`
  suffix) so parallel runs never collide.
- Clean up in the fixture teardown, or isolate per worker (see `speed-and-ci.md`).
- Do not depend on seed data that another test might mutate.

## Network

- Mock external services with `page.route(url, route => route.fulfill({...}))`.
- Assert on the request when the contract matters (`route.request().postDataJSON()`).
- Test both the success and the error path (fulfill with status 500, or `route.abort()`).

## Quality bar before finishing

- Test fails when the feature is broken (temporarily break it and confirm, or
  assert on the effect, not on the click).
- No hard waits, no `networkidle`, no order dependence, no hard-coded ids.
- Passes with `--repeat-each=10`.
