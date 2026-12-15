#!/usr/bin/env bash
# Read-only heuristic scan of a Playwright project. It never writes, installs or runs tests.
# Usage: audit-scan.sh <project-root>
# Output is evidence for an audit, not a verdict: grep counts can be wrong. Confirm by reading code.
set -u

ROOT="${1:-.}"
[ -d "$ROOT" ] || { echo "not a directory: $ROOT" >&2; exit 2; }
cd "$ROOT" || exit 2

EXCL='--exclude-dir=node_modules --exclude-dir=.git --exclude-dir=dist --exclude-dir=build --exclude-dir=playwright-report --exclude-dir=test-results --exclude-dir=blob-report'

# count_in <label> <ERE> <files...>: total matching lines
count_in() { local label="$1" pat="$2"; shift 2
  local n; n=$( [ $# -gt 0 ] && grep -hE -- "$pat" "$@" 2>/dev/null | wc -l | tr -d ' ' || echo 0 )
  printf '%-34s %s\n' "$label" "${n:-0}"; }

# files_in <label> <ERE> <files...>: top 5 files by match count
top_files() { local label="$1" pat="$2"; shift 2
  [ $# -gt 0 ] || return 0
  grep -cE -- "$pat" "$@" 2>/dev/null | grep -v ':0$' | sort -t: -k2 -nr | head -5 \
    | sed "s/^/    $label top: /"; }

echo "## Config"
CONFIGS=$(find . -maxdepth 3 -name 'playwright.config.*' -not -path '*/node_modules/*' 2>/dev/null)
if [ -z "$CONFIGS" ]; then echo "no playwright.config.* found"; else
  for c in $CONFIGS; do echo "config: $c"
    grep -nE 'testDir|fullyParallel|workers|retries|forbidOnly|maxFailures|reporter|trace:|video:|screenshot:|storageState|dependencies|webServer|reuseExistingServer|timeout|expect:|projects|name:' "$c" | head -40
  done
fi

echo; echo "## Playwright version"
grep -hE '"@playwright/test"|"playwright"|"playwright-core"' package.json 2>/dev/null || echo "not in root package.json"

echo; echo "## Test files"
SPECS=$(grep -rlE --include='*.ts' --include='*.js' --include='*.mjs' --include='*.mts' --include='*.tsx' $EXCL "@playwright/test" . 2>/dev/null | grep -vE 'playwright\.config|\.d\.ts$')
# Restrict to the configured testDir when it exists, so helper/probe scripts that also import
# @playwright/test are not counted as tests.
TESTDIR=$(grep -hoE "testDir: *['\"][^'\"]+" $CONFIGS 2>/dev/null | head -1 | sed -E "s/.*['\"]//; s#^\./##; s#/\$##")
if [ -n "$TESTDIR" ] && [ -d "$TESTDIR" ]; then
  ALL_N=$(echo "$SPECS" | grep -c .)
  SPECS=$(echo "$SPECS" | grep -E "^\./$TESTDIR/")
  echo "testDir: $TESTDIR (counting only files under it; $ALL_N files import @playwright/test in total)"
fi
N_SPECS=$(echo "$SPECS" | grep -c . )
echo "files importing @playwright/test (excl. config): $N_SPECS"
# shellcheck disable=SC2086
if [ "$N_SPECS" -gt 0 ]; then
  count_in "test() / it() calls (approx)" '^\s*(test|it)(\.[a-z]+)?\(' $SPECS
  echo "largest files (lines):"; wc -l $SPECS | grep -v ' total$' | sort -nr | head -5 | sed 's/^/    /'

  echo; echo "## Anti-pattern counts"
  count_in "waitForTimeout" 'waitForTimeout\(' $SPECS
  top_files "waitForTimeout" 'waitForTimeout\(' $SPECS
  count_in "networkidle" 'networkidle' $SPECS
  count_in "test.only / describe.only" '\.only\(' $SPECS
  count_in "test.skip / fixme" '\.(skip|fixme)\(' $SPECS
  count_in "serial mode" "mode: *['\"]serial|describe\\.serial" $SPECS
  count_in "page.pause()" 'page\.pause\(' $SPECS
  count_in "legacy page.click/fill/type(sel)" 'page\.(click|fill|type|check|press|hover)\(' $SPECS
  count_in "CSS/XPath locators" "locator\\(['\"\`](#|\\.|//|xpath=|css=)" $SPECS
  count_in ".first()/.nth()/.last()" '\.(first|nth|last)\(' $SPECS
  count_in "non-retrying assert on isVisible" 'expect\(await .*\.(isVisible|isHidden|isEnabled|isChecked|textContent|innerText)\(' $SPECS
  count_in "manual sleep (setTimeout/sleep)" 'setTimeout\(|sleep\(|new Promise\(.*setTimeout' $SPECS
  count_in "hard-coded http(s) URLs" "['\"\`]https?://" $SPECS
  count_in "login via UI (password field)" "getBy(Label|Placeholder)\\(['\"\`/]\\W*[Pp]assword|locator\\(['\"\`][^'\"\`]*(type=.?password|#.*pass)" $SPECS

  echo; echo "## Good-practice signals"
  count_in "getByRole" 'getByRole\(' $SPECS
  count_in "getByLabel/Text/Placeholder" 'getBy(Label|Text|Placeholder)\(' $SPECS
  count_in "getByTestId" 'getByTestId\(' $SPECS
  count_in "page.route / context.route" '\.route\(' $SPECS
  count_in "expect.poll / toPass" 'expect\.poll|toPass\(' $SPECS
  count_in "test.step" 'test\.step\(' $SPECS
  count_in "fixtures (test.extend)" 'test\.extend' $SPECS
  count_in "tags / grep markers" "tag: *\\[|@smoke|@critical" $SPECS
  count_in "beforeEach hooks" 'beforeEach\(' $SPECS
fi

echo; echo "## Auth reuse"
grep -rlE --include='*.ts' --include='*.js' $EXCL "storageState" . 2>/dev/null | head -5 | sed 's/^/storageState used in: /'
find . -name '*.setup.*' -not -path '*/node_modules/*' 2>/dev/null | head -5 | sed 's/^/setup file: /'
if [ -f .gitignore ]; then grep -qE 'playwright/\.auth|\.auth' .gitignore && echo ".gitignore covers auth state: yes" || echo ".gitignore covers auth state: NO (tokens could be committed)"; else echo "no .gitignore"; fi

echo; echo "## CI"
CI_FILES=$(find . -path ./node_modules -prune -o \( -path './.github/workflows/*' -o -name '.gitlab-ci.yml' -o -name 'Jenkinsfile' -o -name 'azure-pipelines.yml' -o -name '.circleci' \) -type f -print 2>/dev/null)
if [ -z "$CI_FILES" ]; then echo "no CI files found"; else
  echo "$CI_FILES" | sed 's/^/ci file: /'
  # shellcheck disable=SC2086
  count_in "playwright test invocations" 'playwright test' $CI_FILES
  count_in "--shard / matrix shard" '\-\-shard|shard:' $CI_FILES
  count_in "blob reporter / merge-reports" 'blob|merge-reports' $CI_FILES
  count_in "browser cache (ms-playwright)" 'ms-playwright' $CI_FILES
  count_in "playwright install" 'playwright install' $CI_FILES
  count_in "--with-deps" '\-\-with-deps' $CI_FILES
  count_in "install all browsers (no name)" 'playwright install( --with-deps)? *$' $CI_FILES
  count_in "dependency cache (setup-node cache)" 'cache: *[a-z]' $CI_FILES
  count_in "upload-artifact" 'upload-artifact' $CI_FILES
  count_in "timeout-minutes" 'timeout-minutes' $CI_FILES
  count_in "--workers=1 / workers 1" '\-\-workers[= ]1\b' $CI_FILES
fi

echo; echo "## Notes"
echo "Counts are line-based heuristics (comments and strings included). Treat as leads, not findings."
