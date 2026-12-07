#!/bin/bash
# Regression tests for statusline-command.sh input handling and pricing.
# Each case feeds one JSON snapshot and checks the output or a side effect.
# Usage: tests/statusline-fixes-test.sh   (exit 0 = all checks passed)
# STATUSLINE_SCRIPT=/path/to/script runs the same cases against another copy.

set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
script="${STATUSLINE_SCRIPT:-$here/../statusline/statusline-command.sh}"
work="$(mktemp -d)" || { echo "mktemp failed, stopping" >&2; exit 2; }
trap 'rm -rf "$work"' EXIT

# Private HOME so the caller's savings switches and ~/.nvm cannot change the output.
export HOME="$work/home"
mkdir -p "$HOME"
unset CC_STATUSLINE_SAVINGS CC_STATUSLINE_TRACE ARKITEKTON_MODEL ARCHITEKTON_MODEL ARKITEKTON_SOURCE ARCHITEKTON_SOURCE

fails=0
pass() { echo "pass: $1"; }
fail() { echo "FAIL: $1"; fails=$((fails + 1)); }

# run JSON -> plain output (colors removed); ESC bytes from the JSON text are kept visible.
run() { printf '%s' "$1" | bash "$script" 2>/dev/null; }
plain() { sed 's/\x1B\[[0-9;]*m//g'; }

base='{"model":{"id":"claude-sonnet-5-5","display_name":"Sonnet"},"workspace":{"current_dir":"/x/proj"},"session_id":"s1","cost":{"total_cost_usd":0.1},"context_window":{"context_window_size":200000,"used_percentage":10}}'

# 1. A JSON string in a numeric field must never run as a command through bash arithmetic.
marker="$work/pwned"
payload=$(jq -n --arg m "$marker" '{context_window:{total_input_tokens:("a[$(touch " + $m + ")]")}}')
run "$payload" >/dev/null
if [ -e "$marker" ]; then fail "numeric field ran a command (arithmetic injection)"; else pass "numeric field cannot run a command"; fi

# 2. Backslashes in text fields must not become escape sequences.
payload=$(jq -n '{model:{id:"claude-sonnet-5-5",display_name:"A\\033[31mB"}}')
out=$(run "$payload" | head -c 4000)
if printf '%s' "$out" | LC_ALL=C grep -q $'A\033'; then fail "display_name backslash became an ESC byte"; else pass "display_name backslash is not interpreted"; fi

# 3. An empty model id must not count as matching the arkitekton model.
out=$(ARKITEKTON_MODEL=opus ARKITEKTON_SOURCE=test run '{"model":{"display_name":"Unknown"},"session_id":"s1"}' | plain)
if [[ "$out" == *"ark:opus("* ]]; then fail "empty model id shows the arkitekton match state"; else pass "empty model id is not shown as a match"; fi
if [[ "$out" == *"ark:opus->"* ]]; then pass "empty model id shows the mismatch form"; else fail "empty model id did not show the mismatch form"; fi

# 4. A percentage above 100 must not give a negative remaining count.
out=$(run "$(printf '%s' "$base" | jq '.context_window.used_percentage = 150')" | plain)
if [[ "$out" =~ -[0-9.]+[kM]?\ left ]]; then fail "used_percentage 150 printed a negative remaining count"; else pass "used_percentage 150 is clamped"; fi
[[ "$out" == *"100% used"* ]] && pass "used_percentage 150 shows 100% used" || fail "used_percentage 150 did not show 100% used"

# 5. Sonnet 4.x ids are priced as Sonnet 4.x, not as Sonnet 5.
for id in claude-sonnet-4-5 claude-sonnet-4-20250514; do
  out=$(run "$(printf '%s' "$base" | jq --arg id "$id" '.model.id = $id')" | plain)
  if [[ "$out" == *'$3.00/$15.00 per 1M'* ]]; then pass "$id priced at 3.00/15.00"; else fail "$id not priced at 3.00/15.00"; fi
done
out=$(run "$base" | plain)
[[ "$out" == *'$2.00/$10.00 per 1M'* ]] && pass "claude-sonnet-5-5 still priced at 2.00/10.00" || fail "claude-sonnet-5-5 price changed"
for id in claude-opus-4-5 claude-opus-5-5; do
  want='$5.00/$25.00'; [ "$id" = claude-opus-5-5 ] && want='$4.00/$20.00'
  out=$(run "$(printf '%s' "$base" | jq --arg id "$id" '.model.id = $id')" | plain)
  [[ "$out" == *"$want per 1M"* ]] && pass "$id priced at $want" || fail "$id not priced at $want"
done

# 6. No workspace in the JSON must not leave an empty segment (two separators in a row).
out=$(run '{"model":{"id":"claude-sonnet-5-5","display_name":"Sonnet"},"session_id":"s1"}' | plain)
if printf '%s\n' "$out" | grep -qE '\| +\|'; then fail "empty workspace printed a stray separator"; else pass "empty workspace prints no stray separator"; fi

# 7. A non-numeric cost must not print printf errors or break the run.
err=$(printf '%s' "$base" | jq '.cost.total_cost_usd = "abc"' | bash "$script" 2>&1 >/dev/null)
[ -z "$err" ] && pass "non-numeric cost prints no errors" || fail "non-numeric cost wrote to stderr: $err"

[ "$fails" -eq 0 ] && echo "all checks passed" || echo "$fails check(s) failed"
exit "$fails"
