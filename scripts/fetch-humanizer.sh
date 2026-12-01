#!/usr/bin/env bash
# Vendors blader/humanizer (MIT) at a pinned commit into Resources/humanizer.
# Usage: scripts/fetch-humanizer.sh [commit-sha]   (defaults to the pinned SHA below; pass "main" to re-pin)
set -euo pipefail
cd "$(dirname "$0")/.."
SHA="${1:-$(cat Resources/humanizer/COMMIT 2>/dev/null || echo main)}"
if [[ "$SHA" == "main" ]]; then
  SHA=$(curl -fsSL https://api.github.com/repos/blader/humanizer/commits/main | python3 -c 'import json,sys;print(json.load(sys.stdin)["sha"])')
fi
base="https://raw.githubusercontent.com/blader/humanizer/$SHA"
curl -fsSL "$base/SKILL.md" -o Resources/humanizer/SKILL.md
curl -fsSL "$base/LICENSE"  -o Resources/humanizer/LICENSE
echo "$SHA" > Resources/humanizer/COMMIT
echo "Vendored blader/humanizer @ $SHA ($(wc -w < Resources/humanizer/SKILL.md) words)"
