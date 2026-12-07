#!/bin/bash
# --- Configuration ---
# Context warning threshold: flag appears when usage exceeds this % of window.
# Adapts automatically to the active model's context window size.
WARN_PCT=90

export PATH="$HOME/.local/bin:$PATH"   # works on any host

input=$(cat)

# --- Extract all fields with a single jq call ---
eval "$(echo "$input" | jq -r '
  @sh "MODEL_NAME=\(.model.display_name // "Unknown")",
  @sh "MODEL_ID=\(.model.id // "")",
  @sh "CWD=\(.workspace.current_dir // "")",
  @sh "PROJECT_DIR=\(.workspace.project_dir // "")",
  @sh "VERSION=\(.version // "?")",
  @sh "SESSION_ID=\(.session_id // "")",
  @sh "COST=\(.cost.total_cost_usd // 0)",
  @sh "PCT_RAW=\(.context_window.used_percentage // 0)",
  @sh "REM_PCT_RAW=\(.context_window.remaining_percentage // 100)",
  @sh "DURATION_MS=\(.cost.total_duration_ms // 0)",
  @sh "API_MS=\(.cost.total_api_duration_ms // 0)",
  @sh "LINES_ADDED=\(.cost.total_lines_added // 0)",
  @sh "LINES_REMOVED=\(.cost.total_lines_removed // 0)",
  @sh "CACHE_WRITTEN=\(.context_window.current_usage.cache_creation_input_tokens // 0)",
  @sh "CACHE_READ=\(.context_window.current_usage.cache_read_input_tokens // 0)",
  @sh "CUR_INPUT=\(.context_window.current_usage.input_tokens // 0)",
  @sh "CUR_OUTPUT=\(.context_window.current_usage.output_tokens // 0)",
  @sh "TOTAL_INPUT=\(.context_window.total_input_tokens // 0)",
  @sh "TOTAL_OUTPUT=\(.context_window.total_output_tokens // 0)",
  @sh "CTX_SIZE=\(.context_window.context_window_size // 200000)",
  @sh "EXCEEDS_200K=\(.exceeds_200k_tokens // false)",
  @sh "VIM_MODE=\(.vim.mode // "")"
' | tr '\n' ';')"

# --- Validate values taken from the JSON ---
# Numbers feed bash arithmetic, where a string such as a[$(cmd)] would run a command.
# Anything that is not a plain number falls back to a safe default.
_num() { [[ ${!1} =~ ^-?[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?$ ]] || printf -v "$1" '%s' "$2"; }
_int() { [[ ${!1} =~ ^[0-9]+$ ]] || printf -v "$1" '%s' "$2"; }
_num COST 0; _num PCT_RAW 0; _num REM_PCT_RAW 100
for _v in DURATION_MS API_MS LINES_ADDED LINES_REMOVED CACHE_WRITTEN CACHE_READ CUR_INPUT CUR_OUTPUT TOTAL_INPUT TOTAL_OUTPUT; do
  _int "$_v" 0
done
_int CTX_SIZE 200000; [ "$CTX_SIZE" -gt 0 ] || CTX_SIZE=200000
# Text from the JSON, git, files and the host name is printed through printf %b, so a
# backslash in it would be read as an escape sequence. Drop backslashes and control characters.
clean() { local s=${1//\\/}; printf '%s' "${s//[[:cntrl:]]/}"; }
MODEL_NAME=$(clean "$MODEL_NAME"); VERSION=$(clean "$VERSION"); VIM_MODE=$(clean "$VIM_MODE")

# --- Real Claude Code version (JSON .version lags after `claude update`) ---
for _pkg in "$HOME"/.nvm/versions/node/*/lib/node_modules/@anthropic-ai/claude-code/package.json; do
  [[ -f "$_pkg" ]] || continue
  _v=$(jq -r '.version // empty' "$_pkg" 2>/dev/null)
  [[ -n "$_v" ]] && VERSION="$_v" && break
done

# --- Derived values ---
PCT=$(printf '%.0f' "$PCT_RAW")
# A percentage outside 0-100 would print a negative "left" count and a bar longer than the box.
[ "$PCT" -lt 0 ] && PCT=0
[ "$PCT" -gt 100 ] && PCT=100
SESSION_SHORT=$(clean "${SESSION_ID:0:8}")
HOST=$(clean "$(hostname -s 2>/dev/null || hostname)")   # host this session runs on (evaluated live)

# --- Number formatting helper (28.9k, 1.2M) ---
fmt_num() {
  local n=$1
  if [ "$n" -ge 1000000 ] 2>/dev/null; then
    printf '%.1fM' "$(echo "scale=2; $n / 1000000" | bc)"
  elif [ "$n" -ge 1000 ] 2>/dev/null; then
    printf '%.1fk' "$(echo "scale=2; $n / 1000" | bc)"
  else
    printf '%d' "$n"
  fi
}

# --- Date/time ---
NOW=$(date '+%Y-%m-%d %H:%M:%S')

# --- Pricing table (per 1M tokens, input / output) ---
# Specific version matches first; family fallbacks catch unversioned IDs.
case "$MODEL_ID" in
  # -- Claude 5.x family --
  # "-5" must follow the family name, or 4.x IDs such as claude-sonnet-4-5 match too.
  *opus-5-5*)                  PRICE_IN="4.00";  PRICE_OUT="20.00" ;;
  *opus-5*)                    PRICE_IN="5.00";  PRICE_OUT="25.00" ;;
  *sonnet-5*)                  PRICE_IN="2.00";  PRICE_OUT="10.00" ;;
  *fable-5*)                   PRICE_IN="10.00"; PRICE_OUT="50.00" ;;
  *mythos-5*)                  PRICE_IN="10.00"; PRICE_OUT="50.00" ;;
  # -- Claude 4.x family --
  *opus*4-8*|*opus-4-8*)       PRICE_IN="5.00";  PRICE_OUT="25.00" ;;
  *opus*4-7*|*opus-4-7*)       PRICE_IN="5.00";  PRICE_OUT="25.00" ;;
  *opus*4-6*|*opus-4-6*)       PRICE_IN="5.00";  PRICE_OUT="25.00" ;;
  *opus*4*)                    PRICE_IN="5.00";  PRICE_OUT="25.00" ;;
  *sonnet*4-6*|*sonnet-4-6*)   PRICE_IN="3.00";  PRICE_OUT="15.00" ;;
  *sonnet*4*)                  PRICE_IN="3.00";  PRICE_OUT="15.00" ;;
  *haiku*4-5*|*haiku-4-5*)     PRICE_IN="1.00";  PRICE_OUT="5.00"  ;;
  *haiku*4*)                   PRICE_IN="1.00";  PRICE_OUT="5.00"  ;;
  # -- Claude 3.7 family --
  *3-7*sonnet*|*sonnet*3-7*)   PRICE_IN="3.00";  PRICE_OUT="15.00" ;;
  # -- Claude 3.5 family (legacy) --
  *3-5*sonnet*|*sonnet*3-5*)   PRICE_IN="3.00";  PRICE_OUT="15.00" ;;
  *3-5*haiku*|*haiku*3-5*)     PRICE_IN="0.80";  PRICE_OUT="4.00"  ;;
  # -- Claude 3 family (legacy) --
  *claude-3*opus*|*opus*3*)    PRICE_IN="15.00"; PRICE_OUT="75.00" ;;
  *claude-3*sonnet*|*sonnet*3*) PRICE_IN="3.00"; PRICE_OUT="15.00" ;;
  *claude-3*haiku*|*haiku*3*)  PRICE_IN="0.25";  PRICE_OUT="1.25"  ;;
  # -- Internal/special models (generic) --
  *fable*|*mythos*)            PRICE_IN="10.00"; PRICE_OUT="50.00" ;;
  # -- Generic family fallbacks --
  *opus*)                      PRICE_IN="5.00";  PRICE_OUT="25.00" ;;
  *sonnet*)                    PRICE_IN="3.00";  PRICE_OUT="15.00" ;;
  *haiku*)                     PRICE_IN="1.00";  PRICE_OUT="5.00"  ;;
  *)                           PRICE_IN="3.00";  PRICE_OUT="15.00" ;;
esac

# --- Cost trace (opt-in, for checking cost math) ---
# With CC_STATUSLINE_TRACE=/path/file.tsv, a row is appended each time the session cost changes.
# Columns: time, session, model id, total cost, last call input, output, cache read, cache write.
# tests/cost-trace-check.sh reads this file.
if [ -n "${CC_STATUSLINE_TRACE:-}" ] && [ -n "$SESSION_ID" ]; then
  _last_cost=$(awk -F'\t' -v s="$SESSION_ID" '$2 == s { c = $4 } END { print c }' "$CC_STATUSLINE_TRACE" 2>/dev/null)
  if [ "$_last_cost" != "$COST" ]; then
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$(date -Is)" "$SESSION_ID" "$MODEL_ID" "$COST" \
      "$CUR_INPUT" "$CUR_OUTPUT" "$CACHE_READ" "$CACHE_WRITTEN" >> "$CC_STATUSLINE_TRACE"
  fi
fi

# --- Token math ---
TOTAL_TOKENS=$((TOTAL_INPUT + TOTAL_OUTPUT))
TOTAL_TOKENS_FMT=$(fmt_num "$TOTAL_TOKENS")
CTX_SIZE_FMT=$(fmt_num "$CTX_SIZE")
REMAINING_TOKENS=$((CTX_SIZE * (100 - PCT) / 100))
REMAINING_FMT=$(fmt_num "$REMAINING_TOKENS")

# --- Cache hit ratio ---
CACHE_TOTAL=$((CACHE_WRITTEN + CACHE_READ))
if [ "$CACHE_TOTAL" -gt 0 ] 2>/dev/null; then
  CACHE_HIT_PCT=$(echo "scale=1; $CACHE_READ * 100 / $CACHE_TOTAL" | bc)
else
  CACHE_HIT_PCT="0.0"
fi

# --- Output tokens/sec ---
if [ "$API_MS" -gt 0 ] 2>/dev/null; then
  TOK_PER_SEC=$(echo "scale=1; $TOTAL_OUTPUT * 1000 / $API_MS" | bc)
else
  TOK_PER_SEC="--"
fi

# --- API time ratio ---
if [ "$DURATION_MS" -gt 0 ] 2>/dev/null; then
  API_RATIO=$(echo "scale=0; $API_MS * 100 / $DURATION_MS" | bc)
else
  API_RATIO="0"
fi

# --- Context bar (20-char wide) ---
BAR_WIDTH=20
FILLED=$((PCT * BAR_WIDTH / 100))
[ "$FILLED" -gt "$BAR_WIDTH" ] && FILLED=$BAR_WIDTH
EMPTY=$((BAR_WIDTH - FILLED))
BAR=""
for ((i=0; i<FILLED; i++)); do BAR="${BAR}="; done
for ((i=0; i<EMPTY; i++)); do BAR="${BAR}-"; done

# --- Elapsed time ---
# Under an hour: 49m 38s. Under a day: 1h 0m. From a day: 1d, or 1d 5h when hours remain.
fmt_duration() {
  local s=$1
  local d=$((s / 86400)) h=$(( (s % 86400) / 3600 )) m=$(( (s % 3600) / 60 ))
  if [ "$d" -gt 0 ]; then
    if [ "$h" -gt 0 ]; then printf '%dd %dh' "$d" "$h"; else printf '%dd' "$d"; fi
  elif [ "$h" -gt 0 ]; then
    printf '%dh %dm' "$h" "$m"
  else
    printf '%dm %02ds' "$m" "$((s % 60))"
  fi
}
DURATION_S=$((DURATION_MS / 1000))
ELAPSED=$(fmt_duration "$DURATION_S")

# --- API time ---
API_S=$((API_MS / 1000))
API_ELAPSED=$(fmt_duration "$API_S")

# --- Cost ---
COST_FMT=$(printf '$%.2f' "$COST")

# --- Formatted numbers ---
CACHE_W_FMT=$(fmt_num "$CACHE_WRITTEN")
CACHE_R_FMT=$(fmt_num "$CACHE_READ")
TOTAL_IN_FMT=$(fmt_num "$TOTAL_INPUT")
TOTAL_OUT_FMT=$(fmt_num "$TOTAL_OUTPUT")
CUR_IN_FMT=$(fmt_num "$CUR_INPUT")
CUR_OUT_FMT=$(fmt_num "$CUR_OUTPUT")

# --- Colors (optimized for dark backgrounds) ---
# Bright variants (9x) with bold for the warm colors: the plain 31/32/33 codes render as
# dull dark red, green and brown-orange on most dark themes.
CYAN='\033[1;96m'
GREEN='\033[1;92m'
YELLOW='\033[1;93m'
RED='\033[1;91m'
MAGENTA='\033[1;95m'
WHITE='\033[97m'  # Bright white for plain text on dark backgrounds
GREY='\033[1;97m' # Timestamp: bold bright white (plain grey reads as dark on most themes)
BOLD='\033[1m'
RESET='\033[0m'

if [ "$PCT" -ge 90 ]; then BAR_COLOR="$RED"
elif [ "$PCT" -ge 70 ]; then BAR_COLOR="$YELLOW"
else BAR_COLOR="$GREEN"
fi

# --- Warning flags (model-aware) ---
# Compute the token threshold from WARN_PCT and actual context window size.
# Opus 1M at 80% = 800k; Sonnet/Haiku 200k at 80% = 160k.
WARN_TOKENS=$((CTX_SIZE * WARN_PCT / 100))
WARN_TOKENS_FMT=$(fmt_num "$WARN_TOKENS")
FLAGS=""
if [ "$PCT" -ge "$WARN_PCT" ]; then
  FLAGS="${RED}>${WARN_TOKENS_FMT}${RESET} "
fi
if [ -n "$VIM_MODE" ]; then
  FLAGS="${FLAGS}${MAGENTA}[${VIM_MODE}]${RESET} "
fi

# --- Terminal width ---
# Claude Code runs the statusline with no controlling terminal, so /dev/tty fails and
# the COLUMNS it passes can be stale after a resize. Walk up the process tree to the
# first ancestor that owns a pts device and ask that device for its size.
# tput is skipped on purpose: without a tty it reports a bogus 80.
ancestor_tty() {
  local p=$$ t
  while [ "$p" -gt 1 ]; do
    t="$(ps -o tty= -p "$p" 2>/dev/null | tr -d ' ')"
    if [ -n "$t" ] && [ "$t" != "?" ]; then echo "$t"; return 0; fi
    p="$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')"
    [ -z "$p" ] && return 1
  done
  return 1
}

COLS=""
COLS_SRC=""
if [ -n "${CC_STATUSLINE_COLS:-}" ]; then
  COLS="$CC_STATUSLINE_COLS"; COLS_SRC="override"
else
  TTY_DEV="$(ancestor_tty)"
  if [ -n "$TTY_DEV" ] && [ -r "/dev/$TTY_DEV" ]; then
    COLS="$({ stty size <"/dev/$TTY_DEV"; } 2>/dev/null | awk '{print $2}')"
    [ -n "$COLS" ] && COLS_SRC="ancestor:$TTY_DEV"
  fi
  if [ -z "$COLS" ] && [ -n "${COLUMNS:-}" ]; then COLS="$COLUMNS"; COLS_SRC="COLUMNS"; fi
fi
if ! [[ "$COLS" =~ ^[0-9]+$ ]] || [ "$COLS" -lt 20 ]; then COLS=120; COLS_SRC="default"; fi
# Claude Code indents the statusline 2 columns and truncates with an ellipsis past col-4 (measured at 80 cols), so keep a 5 column margin.
MAX_W=$((COLS - 5))

if [ -n "${CC_STATUSLINE_DEBUG:-}" ] || [ -e "$HOME/.claude/statusline-debug" ]; then
  printf '%s cols=%s src=%s COLUMNS=%s\n' "$(date -Is)" "$COLS" "$COLS_SRC" "${COLUMNS:-}" >>"$HOME/.claude/statusline-debug.log" 2>/dev/null
fi

# --- Segment packing ---
# Each segment is one labelled value. A row breaks only between segments, at a " | "
# divider, so no value is ever cut in half.
SEP_PLAIN=" | "
SEP_COLOR="${WHITE} | ${RESET}"
SEG_PLAIN=()
SEG_COLOR=()

seg() { SEG_PLAIN+=("$1"); SEG_COLOR+=("${2:-${WHITE}$1${RESET}}"); }

flush_segs() {
  local line="" plain_len=0 i add
  for ((i = 0; i < ${#SEG_PLAIN[@]}; i++)); do
    add=${#SEG_PLAIN[i]}
    if [ -n "$line" ] && [ $((plain_len + ${#SEP_PLAIN} + add)) -gt "$MAX_W" ]; then
      printf '%b\n' "$line"
      line=""; plain_len=0
    fi
    if [ -n "$line" ]; then
      line="${line}${SEP_COLOR}${SEG_COLOR[i]}"
      plain_len=$((plain_len + ${#SEP_PLAIN} + add))
    else
      line="${SEG_COLOR[i]}"
      plain_len=$add
    fi
  done
  [ -n "$line" ] && printf '%b\n' "$line"
  SEG_PLAIN=(); SEG_COLOR=()
}

# --- arkitekton indicator ---
# The wrapper exports ARKITEKTON_MODEL and ARKITEKTON_SOURCE at session start. Before arkitekton
# 0.9.0 the names were spelled ARCHITEKTON_*; both are read so a session started by an old wrapper
# still shows. Unset means the session did not start through the wrapper. A model mismatch means
# the user switched models mid-session.
ARK_MODEL=$(clean "${ARKITEKTON_MODEL:-${ARCHITEKTON_MODEL:-}}")
ARK_SOURCE=$(clean "${ARKITEKTON_SOURCE:-${ARCHITEKTON_SOURCE:-}}")
if [ -z "$ARK_MODEL" ]; then
  ARK_PLAIN="ark:off"; ARK_COLOR="${RED}${ARK_PLAIN}${RESET}"
# An empty MODEL_ID would match every ARK_MODEL, so it counts as a mismatch instead.
elif [ -n "$MODEL_ID" ] && [[ "$MODEL_ID" == *"$ARK_MODEL"* || "$ARK_MODEL" == *"$MODEL_ID"* ]]; then
  ARK_PLAIN="ark:${ARK_MODEL}(${ARK_SOURCE:-?})"; ARK_COLOR="${GREEN}${ARK_PLAIN}${RESET}"
else
  LIVE_FAMILY="${MODEL_NAME%% *}"
  ARK_PLAIN="ark:${ARK_MODEL}->${LIVE_FAMILY,,}"; ARK_COLOR="${YELLOW}${ARK_PLAIN}${RESET}"
fi

# --- arkitekton savings ---
# arkitekton's Stop hook rewrites a small state file after every turn: what this session cost
# and what the same tokens would have cost at the baseline model. Off with CC_STATUSLINE_SAVINGS=off
# or the file ~/.claude/statusline-no-savings.
SAVINGS_PLAIN=""; SAVINGS_COLOR=""
if [ "${CC_STATUSLINE_SAVINGS:-on}" != "off" ] && [ ! -e "$HOME/.claude/statusline-no-savings" ] && [ -n "$SESSION_ID" ]; then
  _state="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/arkitekton/state/session-${SESSION_ID}.json"
  [ -r "$_state" ] || _state="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/architekton/state/session-${SESSION_ID}.json"
  if [ -r "$_state" ]; then
    _saved=$(jq -r '.saved_usd // empty' "$_state" 2>/dev/null)
    _base=$(clean "$(jq -r '.baseline // "baseline"' "$_state" 2>/dev/null)")
    if [ -n "$_saved" ]; then
      if awk -v s="$_saved" 'BEGIN{exit !(s >= 0)}'; then
        SAVINGS_PLAIN=$(printf 'vs %s saved $%.2f' "$_base" "$_saved"); SAVINGS_COLOR="${GREEN}${SAVINGS_PLAIN}${RESET}"
      else
        SAVINGS_PLAIN=$(printf 'vs %s extra $%.2f' "$_base" "${_saved#-}"); SAVINGS_COLOR="${RED}${SAVINGS_PLAIN}${RESET}"
      fi
    fi
  fi
fi

# --- Output ---

# Blank line to absorb one-time informational messages (e.g. "switched from npm to native installer")
# that Claude Code prints before the statusline, which would otherwise truncate the last line.
printf "\n"

# Group A: identity, architekton state, context, cost
seg "[${MODEL_NAME}]" "${CYAN}${BOLD}[${MODEL_NAME}]${RESET}"
seg "$ARK_PLAIN" "$ARK_COLOR"
seg "v${VERSION}"
seg "sid:${SESSION_SHORT}"
seg "$HOST" "${YELLOW}${BOLD}${HOST}${RESET}"
# Project version next to the folder name: MAJOR.MINOR.PATCH+SHORTHASH (SemVer build metadata).
# Source: pyproject.toml, package.json, VERSION, then the newest CHANGELOG.md heading. Hash: git, 7 chars.
PROJ_ROOT="${PROJECT_DIR:-$CWD}"
PROJ_VER=""
if [ -n "$PROJ_ROOT" ] && [ -d "$PROJ_ROOT" ]; then
  if [ -r "$PROJ_ROOT/pyproject.toml" ]; then
    PROJ_VER=$(sed -n 's/^version *= *"\(.*\)"/\1/p' "$PROJ_ROOT/pyproject.toml" | head -1)
  fi
  if [ -z "$PROJ_VER" ] && [ -r "$PROJ_ROOT/package.json" ]; then
    PROJ_VER=$(jq -r '.version // empty' "$PROJ_ROOT/package.json" 2>/dev/null)
  fi
  if [ -z "$PROJ_VER" ] && [ -r "$PROJ_ROOT/VERSION" ]; then
    PROJ_VER=$(head -1 "$PROJ_ROOT/VERSION")
  fi
  if [ -z "$PROJ_VER" ] && [ -r "$PROJ_ROOT/CHANGELOG.md" ]; then
    PROJ_VER=$(sed -n 's/^## \[\([0-9][0-9.]*\)\].*/\1/p' "$PROJ_ROOT/CHANGELOG.md" | head -1)
  fi
  if [ -n "$PROJ_VER" ]; then
    PROJ_SHA=$(git -C "$PROJ_ROOT" rev-parse --short=7 HEAD 2>/dev/null)
    PROJ_VER="v${PROJ_VER}${PROJ_SHA:+"+$PROJ_SHA"}"
  fi
fi
# Name is the project the session started in and never changes. A " > " barrier then shows cwd:
# relative below the project, absolute and red outside it (filesystem view, not project view).
PROJ_NAME=$(clean "${PROJ_ROOT##*/}")
PROJ_VER=$(clean "$PROJ_VER")
PROJ_LABEL="$PROJ_NAME${PROJ_VER:+ $PROJ_VER}"
if [ "$CWD" = "$PROJ_ROOT" ]; then
  # No workspace in the JSON leaves the label empty; an empty segment would print a stray separator.
  [ -n "$PROJ_LABEL" ] && seg "$PROJ_LABEL"
elif [ -n "$PROJ_ROOT" ] && [ "${CWD#"$PROJ_ROOT"/}" != "$CWD" ]; then
  seg "$PROJ_LABEL > $(clean "${CWD#"$PROJ_ROOT"/}")"
else
  CWD_SHOWN=$(clean "${CWD/#"$HOME"/\~}")
  seg "$PROJ_LABEL > $CWD_SHOWN" "${WHITE}$PROJ_LABEL > ${RESET}${RED}${CWD_SHOWN}${RESET}"
fi
CTX_PLAIN="[${BAR}] ${PCT}% used, ${REMAINING_FMT} left of ${CTX_SIZE_FMT}"
seg "$CTX_PLAIN" "${BAR_COLOR}[${BAR}]${RESET}${WHITE} ${PCT}% used, ${REMAINING_FMT} left of ${CTX_SIZE_FMT}${RESET}"
# Cost and savings share one segment so a row break cannot fall between them.
COST_PLAIN="cost ${COST_FMT}"; COST_COLOR="${YELLOW}${COST_PLAIN}${RESET}"
if [ -n "$SAVINGS_PLAIN" ]; then
  seg "${COST_PLAIN} · ${SAVINGS_PLAIN}" "${COST_COLOR}${WHITE} · ${RESET}${SAVINGS_COLOR}"
else
  seg "$COST_PLAIN" "$COST_COLOR"
fi
if [ "$PCT" -ge "$WARN_PCT" ]; then seg ">${WARN_TOKENS_FMT}" "${RED}>${WARN_TOKENS_FMT}${RESET}"; fi
if [ -n "$VIM_MODE" ]; then seg "[${VIM_MODE}]" "${MAGENTA}[${VIM_MODE}]${RESET}"; fi

# Group B continues the same stream, so a group-B value can share a row with group-A values.
seg "tok: ${TOTAL_IN_FMT} in + ${TOTAL_OUT_FMT} out = ${TOTAL_TOKENS_FMT}" \
    "${WHITE}tok: ${GREEN}${TOTAL_IN_FMT} in${RESET}${WHITE} + ${YELLOW}${TOTAL_OUT_FMT} out${RESET}${WHITE} = ${TOTAL_TOKENS_FMT}${RESET}"
seg "ctx ${CUR_IN_FMT} in + ${CUR_OUT_FMT} out"
seg "cache ${CACHE_W_FMT} w, ${CACHE_R_FMT} r (${CACHE_HIT_PCT}%)" \
    "${WHITE}cache ${CACHE_W_FMT} w, ${CACHE_R_FMT} r (${CYAN}${CACHE_HIT_PCT}%${RESET}${WHITE})${RESET}"
seg "up ${ELAPSED}"
seg "api ${API_ELAPSED} (${API_RATIO}%)"
seg "${TOK_PER_SEC} tok/s"
seg "\$${PRICE_IN}/\$${PRICE_OUT} per 1M"
if [ "$LINES_ADDED" -gt 0 ] || [ "$LINES_REMOVED" -gt 0 ]; then
  seg "+${LINES_ADDED}/-${LINES_REMOVED}" "${GREEN}+${LINES_ADDED}${RESET}${WHITE}/${RESET}${RED}-${LINES_REMOVED}${RESET}"
fi
seg "$NOW" "${GREY}${NOW}${RESET}"
flush_segs
