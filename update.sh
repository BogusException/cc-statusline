#!/usr/bin/env bash
# The one command to update a host: grab the latest commits from origin, smoke-test them,
# roll back if the test fails, and repair the statusline link if it is missing.
set -euo pipefail

main() {
  local repo before count
  repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  cd "$repo"

  if ! git diff --quiet || ! git diff --cached --quiet; then
    echo "tracked files have local changes; commit or stash them first" >&2
    exit 1
  fi

  git fetch --quiet origin
  count="$(git rev-list --count HEAD..@{u})"
  before="$(git rev-parse HEAD)"

  if [[ "$count" -gt 0 ]]; then
    git pull --quiet --ff-only
  fi

  # Sourced after the pull so the helpers match the checkout that is now on disk.
  REPO="$repo"
  source "$repo/lib/common.sh"

  if [[ "$count" -gt 0 ]] && ! smoke_test; then
    echo "smoke test failed after pull, rolling back to ${before:0:7}" >&2
    git reset --quiet --hard "$before"
    exit 1
  fi

  if [[ "$count" -eq 0 ]]; then
    echo "Already up to date at $(git rev-parse --short HEAD)."
  else
    echo "Updated ${before:0:7} -> $(git rev-parse --short HEAD):"
    git log --oneline "$before"..HEAD
  fi

  if ! link_is_current; then
    smoke_test || { echo "smoke test failed, not linking" >&2; exit 1; }
    install_link
  fi
}

# The pull can rewrite this file while bash is reading it. Run in a function and exit here.
main "$@"
exit $?
