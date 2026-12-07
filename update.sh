#!/usr/bin/env bash
# The one command to update a host: fetch the latest commits from origin, smoke-test them in
# a scratch checkout, move this checkout forward only if the test passes, and repair the
# statusline link if it is missing.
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
    # Smoke-test the new commits in a scratch checkout first. The statusline links into this
    # checkout, so a bad commit must never land here: it would go live on the next redraw.
    scratch="$(mktemp -d)" || exit 1
    git worktree add --quiet --detach "$scratch/new" '@{u}'
    if ! ( REPO="$scratch/new"; source "$scratch/new/lib/common.sh"; smoke_test ); then
      git worktree remove --force "$scratch/new"; rm -rf "$scratch"
      echo "smoke test failed on the new commits, not updating (still at ${before:0:7})" >&2
      exit 1
    fi
    git worktree remove --force "$scratch/new"; rm -rf "$scratch"
    git merge --quiet --ff-only '@{u}'
  fi

  # Sourced after the merge so the helpers match the checkout that is now on disk.
  REPO="$repo"
  source "$repo/lib/common.sh"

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
