#!/usr/bin/env bash
# Measures the hardware footprint of a command (e.g. a Playwright run): peak memory of the
# whole process tree, CPU utilization, and disk used by artifacts.
# It RUNS the command you give it. Only use it where running the tests is allowed.
# Usage: measure-resources.sh [--interval SEC] -- <command...>
#   e.g. measure-resources.sh -- npx playwright test --workers=2
# Works on macOS and Linux (uses ps, bash `times`, du). Values are sampled, so short spikes can be missed.
set -u

INTERVAL=1
if [ "${1:-}" = "--interval" ]; then INTERVAL="$2"; shift 2; fi
[ "${1:-}" = "--" ] && shift
[ $# -gt 0 ] || { echo "usage: measure-resources.sh [--interval SEC] -- <command...>" >&2; exit 2; }

ncpu=$( (sysctl -n hw.logicalcpu 2>/dev/null || nproc 2>/dev/null || echo 1) | head -1 )
if [ "$(uname)" = "Darwin" ]; then
  total_mem_kb=$(( $(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1024 ))
else
  total_mem_kb=$(awk '/MemTotal/ {print $2}' /proc/meminfo 2>/dev/null || echo 0)
fi

# tree_stats <root_pid>: prints "<total_rss_kb> <process_count> <browser_count>" for root + descendants
tree_stats() {
  ps -A -o pid=,ppid=,rss=,command= 2>/dev/null | awk -v root="$1" '
    { pid=$1; ppid[pid]=$2; rss[pid]=$3; cmd[pid]=$0; n++; ids[n]=pid }
    END {
      inset[root]=1; changed=1
      while (changed) { changed=0
        for (i=1;i<=n;i++) { p=ids[i]; if (!(p in inset) && (ppid[p] in inset)) { inset[p]=1; changed=1 } } }
      for (i=1;i<=n;i++) { p=ids[i]; if (p in inset) { sum+=rss[p]; cnt++
        if (cmd[p] ~ /(chrom|firefox|webkit|headless_shell|Playwright)/ && cmd[p] ~ /--type=|MiniBrowser|firefox|chrome-headless-shell| --headless/) b++ } }
      printf "%d %d %d\n", sum, cnt, b }'
}

start=$(date +%s)
# bash's `time` keyword reports user+sys CPU of the command and the children it waited for.
# Its report goes to a file; the command's own stderr is kept on the real stderr (fd 3).
# (The `times` builtin returns zeros on macOS bash 3.2, so it is not used.)
tf=$(mktemp "${TMPDIR:-/tmp}/measure-resources.XXXXXX")
trap 'rm -f "$tf"' EXIT
TIMEFORMAT='%U %S'
{ time "$@" 2>&3; } 2>"$tf" 3>&2 &
cmd_pid=$!
peak_kb=0; peak_procs=0; peak_browsers=0; samples=0
while kill -0 "$cmd_pid" 2>/dev/null; do
  read -r kb procs br <<<"$(tree_stats "$cmd_pid")"
  [ "${kb:-0}" -gt "$peak_kb" ] && peak_kb=$kb
  [ "${procs:-0}" -gt "$peak_procs" ] && peak_procs=$procs
  [ "${br:-0}" -gt "$peak_browsers" ] && peak_browsers=$br
  samples=$((samples+1))
  sleep "$INTERVAL"
done
wait "$cmd_pid"; rc=$?
end=$(date +%s); wall=$(( end - start )); [ "$wall" -lt 1 ] && wall=1

cpu_secs=$(tail -1 "$tf" | awk 'NF>=2 { print $1 + $2; found=1 } END { if (!found) print "NA" }')

echo "## Resource footprint"
echo "exit code:               $rc"
echo "wall time:               ${wall}s (samples: $samples, every ${INTERVAL}s)"
echo "logical CPUs:            $ncpu"
if [ "$cpu_secs" = "NA" ]; then echo "CPU time (user+sys):     unavailable"
else awk -v c="$cpu_secs" -v w="$wall" -v n="$ncpu" 'BEGIN { printf "CPU time (user+sys):     %.1fs  => avg utilization %.0f%% of %d CPUs\n", c, 100*c/(w*n), n }'; fi
awk -v k="$peak_kb" -v t="$total_mem_kb" 'BEGIN {
  printf "peak memory (RSS sum):   %.0f MB", k/1024
  if (t>0) printf "  (%.0f%% of %.0f MB total)", 100*k/t, t/1024
  printf "\n" }'
echo "peak process count:      $peak_procs (browser-like: $peak_browsers)"

echo "## Disk (artifacts and caches, if present)"
for d in test-results playwright-report blob-report playwright/.auth node_modules "$HOME/.cache/ms-playwright" "$HOME/Library/Caches/ms-playwright"; do
  [ -e "$d" ] && printf '%-40s %s\n' "$d" "$(du -sh "$d" 2>/dev/null | cut -f1)"
done
echo
echo "Notes: RSS summed over processes double-counts shared pages, so treat peak memory as an upper bound."
echo "Sampling at ${INTERVAL}s can miss short spikes; an OOM kill means the real peak was higher."
exit "$rc"
