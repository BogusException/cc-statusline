# Shared by install.sh and update.sh. Source it; do not run it.
# The caller sets REPO to the checkout folder first.

SRC="$REPO/statusline/statusline-command.sh"
DEST="$HOME/.claude/statusline-command.sh"
SAMPLE="$REPO/tests/sample-input.json"

smoke_test() {
  local out
  bash -n "$SRC" || return 1
  out="$(env -u ARKITEKTON_MODEL -u ARCHITEKTON_MODEL bash "$SRC" <"$SAMPLE" 2>&1)" || return 1
  [[ "$out" == *"ark:off"* ]] || return 1
}

link_is_current() {
  [[ -L "$DEST" && "$(readlink "$DEST")" == "$SRC" ]]
}

install_link() {
  mkdir -p "$HOME/.claude/backups"
  if [[ -e "$DEST" && ! -L "$DEST" ]]; then
    local bak
    bak="$HOME/.claude/backups/statusline-command.sh.$(date +%Y%m%d-%H%M%S-%N).bak"
    cp -p "$DEST" "$bak"
    cmp -s "$DEST" "$bak" || { echo "backup failed, stopping" >&2; exit 1; }
    echo "backed up to $bak"
  fi
  ln -sfn "$SRC" "$DEST"
  echo "linked $DEST -> $SRC"
}
