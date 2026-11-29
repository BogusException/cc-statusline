#!/usr/bin/env bash
# First-time setup on a host: smoke-test the script, back up any old one, link it into ~/.claude.
# Later changes need no install. Run ./update.sh to pull and apply them.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$REPO/lib/common.sh"

smoke_test || { echo "smoke test failed, not installing" >&2; exit 1; }
install_link
