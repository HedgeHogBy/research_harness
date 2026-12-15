#!/usr/bin/env bash
# End-to-end dry run on the fixture workspace with a canned run tree (no LLM calls):
# exercises estimate, every contract validator, and deck rendering. Does not touch workspaces/CURRENT.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
WSD=workspaces/_dry-run
rm -rf "$WSD"; mkdir -p "$WSD/runs"
cp fixtures/workspace/workspace.yaml fixtures/workspace/brief.md "$WSD/"
cp -R fixtures/workspace/run "$WSD/runs/dry-run"
export SD_WORKSPACE="$WSD" SD_RUN=dry-run
node_modules/.bin/tsx scripts/estimate.ts
node_modules/.bin/tsx scripts/validate.ts all
bash scripts/deck.sh
test -s "$WSD/runs/dry-run/deck/deck.pdf" && echo "DRY RUN PASSED: $WSD/runs/dry-run/deck/deck.pdf"
