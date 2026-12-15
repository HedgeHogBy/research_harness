#!/usr/bin/env bash
# One 1-turn call per vendor through dispatch.sh; checks ok + ledger line. Skips a CLI that is not installed.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
WSD=workspaces/_smoke; R="$WSD/runs/smoke"
rm -rf "$WSD"; mkdir -p "$R/raw"; cp fixtures/workspace/workspace.yaml fixtures/workspace/brief.md "$WSD/"
export SD_WORKSPACE="$WSD" SD_RUN=smoke
P=$R/prompt.md
cat > "$P" <<'P'
Smoke test. Do not use any tools except listing skills you already know about. Reply in exactly 3 lines:
1. OK
2. Comma-separated names of available skills whose name starts with "sd-" (or "none")
3. "web: yes" if you have a web search tool available, else "web: no"
P
FAIL=0
for v in claude codex; do
  rm -f "$R/$v.md"
  bash scripts/dispatch.sh "$v" none "$P" "$R/$v.md" --web; rc=$?
  if [ $rc -eq 4 ]; then echo "SKIP $v (CLI not installed)"; continue; fi
  if [ $rc -eq 0 ] && grep -q "^.*OK" "$R/$v.md"; then echo "PASS $v:"; sed 's/^/    /' "$R/$v.md"; else echo "FAIL $v (rc=$rc), see $R/raw/"; FAIL=1; fi
done
echo "ledger lines: $(wc -l < $R/ledger.jsonl 2>/dev/null || echo 0)"
exit $FAIL
