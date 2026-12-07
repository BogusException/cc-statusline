#!/bin/bash
# Checks the cost trace written by statusline-command.sh when CC_STATUSLINE_TRACE is set.
# For each row after the first in a session, the cost change should equal the last call's
# tokens priced at that call's model. Prices come from the statusline's own pricing table.
# Usage: tests/cost-trace-check.sh TRACE.tsv [TOLERANCE_USD]
# The first row of each session has no earlier cost to diff against, so it is not checked.
# Each row is compared with the previous row of the same session, so sessions may interleave.
# Exit 0 when every row matches, 1 when any row is off, 2 on bad input, a missing price,
# or when no row could be checked (a trace with one row per session proves nothing).

set -u
here="$(cd "$(dirname "$0")" && pwd)"
script="$here/../statusline/statusline-command.sh"
trace="${1:-}"
tol="${2:-0.000001}"

if [ -z "$trace" ] || [ ! -r "$trace" ]; then
  echo "usage: $0 TRACE.tsv [TOLERANCE_USD]" >&2
  exit 2
fi

# Cache write is priced at 1.25x input (5 minute TTL). The trace does not record the TTL,
# so a 1 hour cache write shows up here as a mismatch.
prices() {
  local block
  MODEL_ID="$1"
  block="$(sed -n '/^case "\$MODEL_ID" in/,/^esac/p' "$script")"
  # An empty block means the pricing table moved; print nothing so the caller stops.
  [ -n "$block" ] || return 0
  eval "$block"
  echo "$PRICE_IN $PRICE_OUT"
}

fail=0
checked=0
declare -A prev_cost
while IFS=$'\t' read -r stamp session model cost cur_in cur_out cache_read cache_write; do
  if [ -n "${prev_cost[$session]+x}" ]; then
    read -r p_in p_out < <(prices "$model")
    if [ -z "$p_in" ] || [ -z "$p_out" ]; then
      echo "no price found for model '$model' in $script" >&2
      exit 2
    fi
    expected=$(awk -v i="$cur_in" -v o="$cur_out" -v r="$cache_read" -v w="$cache_write" \
      -v pi="$p_in" -v po="$p_out" \
      'BEGIN { printf "%.8f", (i*pi + o*po + r*pi*0.10 + w*pi*1.25) / 1000000 }')
    delta=$(awk -v a="$cost" -v b="${prev_cost[$session]}" 'BEGIN { printf "%.8f", a - b }')
    diff=$(awk -v d="$delta" -v e="$expected" -v t="$tol" \
      'BEGIN { x = d - e; if (x < 0) x = -x; print (x <= t) ? "ok" : "MISMATCH" }')
    printf '%-8s %-26s %-22s delta=%s expected=%s\n' "$diff" "$stamp" "$model" "$delta" "$expected"
    [ "$diff" = "ok" ] || fail=1
    checked=$((checked + 1))
  fi
  prev_cost[$session]="$cost"
done < "$trace"

if [ "$checked" -eq 0 ]; then
  echo "no row could be checked: the trace needs two or more rows in one session" >&2
  exit 2
fi
exit "$fail"
