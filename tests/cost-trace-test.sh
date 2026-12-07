#!/bin/bash
# End-to-end check of the cost trace. Feeds fixed JSON snapshots to the statusline across a
# mid-session model switch, then checks each cost step against its tokens and price.
# Also checks that a wrong cost step is caught, and that the savings label names the baseline.
# Usage: tests/cost-trace-test.sh   (exit 0 = all checks passed)

set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
script="$here/../statusline/statusline-command.sh"
check="$here/cost-trace-check.sh"
work="$(mktemp -d)" || { echo "mktemp failed, stopping" >&2; exit 2; }
trap 'rm -rf "$work"' EXIT

# Run in a private HOME so the caller's savings switches (CC_STATUSLINE_SAVINGS, the
# ~/.claude/statusline-no-savings file) cannot change the result.
export HOME="$work/home"
mkdir -p "$HOME"
unset CC_STATUSLINE_SAVINGS

session="test-0000-session"
cfg="$work/config"
mkdir -p "$cfg/arkitekton/state"
printf '{"session_id":"%s","baseline":"opus","saved_usd":3.5}\n' "$session" > "$cfg/arkitekton/state/session-$session.json"
trace="$work/trace.tsv"

# snapshot MODEL_ID COST IN OUT CACHE_READ
snapshot() {
  jq -n --arg id "$1" --argjson cost "$2" --argjson in "$3" --argjson out "$4" --argjson cr "$5" --arg sid "$session" '{
    session_id: $sid, model: {id: $id, display_name: $id}, version: "t",
    cost: {total_cost_usd: $cost, total_duration_ms: 1000, total_api_duration_ms: 100},
    context_window: {context_window_size: 200000, used_percentage: 1, remaining_percentage: 99,
      current_usage: {input_tokens: $in, output_tokens: $out, cache_read_input_tokens: $cr,
                      cache_creation_input_tokens: 0}}}' |
    CC_STATUSLINE_TRACE="$trace" CLAUDE_CONFIG_DIR="$cfg" bash "$script" >/dev/null 2>"$work/snapshot.err"
}

fails=0
step() { if "$@"; then echo "pass: $*"; else echo "FAIL: $*"; fails=$((fails + 1)); fi; }

# Three calls, one model switch each. Cumulative cost is what Claude Code reports.
# A failed snapshot counts as a failure, and its stderr is shown.
step snapshot claude-sonnet-5-5 0.0012 100 100 0       # 100 in at $2 + 100 out at $10 per 1M = 0.0012
step snapshot claude-opus-5-5   0.0020 100 0   1000    # 100 in at $4 + 1000 cache read at $0.40 = 0.0008
step snapshot claude-haiku-4-5  0.0025 0   100 0       # 100 out at $5 per 1M = 0.0005
[ -s "$work/snapshot.err" ] && cat "$work/snapshot.err"

step test -s "$trace"
step test "$(wc -l < "$trace")" -eq 3
step bash "$check" "$trace"

# A wrong step: the cost jumps by 0.0325 (0.0025 -> 0.0350) where the tokens only justify 0.0005.
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -Is)" "$session" claude-haiku-4-5 0.0350 0 100 0 0 >> "$trace"
bash "$check" "$trace" >"$work/neg.out" 2>&1; rc=$?
if [ "$rc" -eq 1 ] && grep -q MISMATCH "$work/neg.out"; then
  echo "pass: checker rejects a wrong cost step (exit 1, MISMATCH reported)"
else
  echo "FAIL: checker did not reject a wrong cost step with exit 1 (got exit $rc)"; fails=$((fails + 1))
fi

# Checker must not pass when it checked nothing: one row per session.
row() { printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -Is)" "$1" "$2" "$3" "$4" "$5" 0 0; }
{ row sess-a claude-sonnet-5-5 0.0012 100 100; row sess-b claude-sonnet-5-5 0.0012 100 100; } > "$work/one-row.tsv"
bash "$check" "$work/one-row.tsv" >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 2 ]; then echo "pass: checker exits 2 when no row could be checked"
else echo "FAIL: checker exit $rc on a trace with no checkable row"; fails=$((fails + 1)); fi

# Interleaved sessions: A2 follows B1 in the file but must still be compared with A1.
{ row sess-a claude-sonnet-5-5 0.0012 100 100; row sess-b claude-sonnet-5-5 0.0012 100 100
  row sess-a claude-sonnet-5-5 0.0500 100 100; } > "$work/interleaved.tsv"
bash "$check" "$work/interleaved.tsv" >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 1 ]; then echo "pass: checker compares each row with its own session's previous row"
else echo "FAIL: checker exit $rc on an interleaved trace with a wrong step"; fails=$((fails + 1)); fi

# A pricing table that cannot be found must stop the checker, not price every call at zero.
mkdir -p "$work/fake/tests" "$work/fake/statusline"
cp "$check" "$work/fake/tests/cost-trace-check.sh"
printf '#!/bin/bash\n:\n' > "$work/fake/statusline/statusline-command.sh"
{ row sess-a claude-sonnet-5-5 0.0012 100 100; row sess-a claude-sonnet-5-5 0.0012 0 0; } > "$work/zero-delta.tsv"
bash "$work/fake/tests/cost-trace-check.sh" "$work/zero-delta.tsv" >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 2 ]; then echo "pass: checker exits 2 when the price table is missing"
else echo "FAIL: checker exit $rc with no price table"; fails=$((fails + 1)); fi

# The savings label names the baseline from the state file.
out=$(jq -n --arg sid "$session" '{session_id:$sid, model:{id:"claude-sonnet-5-5",display_name:"S"}, cost:{total_cost_usd:0.5}}' |
  CLAUDE_CONFIG_DIR="$cfg" bash "$script" 2>/dev/null)
if [[ "$out" == *"vs opus saved \$3.50"* ]]; then
  echo "pass: savings label names the baseline"
else
  echo "FAIL: savings label names the baseline"; fails=$((fails + 1))
fi

[ "$fails" -eq 0 ] && echo "all checks passed" || echo "$fails check(s) failed"
exit "$fails"
