#!/usr/bin/env bash
# Copy the harness (no workspaces, no history) into a fresh git repo, e.g. to publish it without the
# workspace content that lives in this repo's history.  usage: export-harness.sh <dest-dir>
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
DEST="${1:?usage: export-harness.sh <dest-dir>}"
[ -e "$DEST" ] && [ -n "$(ls -A "$DEST" 2>/dev/null)" ] && { echo "$DEST exists and is not empty" >&2; exit 2; }
mkdir -p "$DEST"
# Tracked + new-but-not-ignored files, minus every workspace (only workspaces/README.md is exported) and past reviews.
git ls-files --cached --others --exclude-standard -z | while IFS= read -r -d '' f; do
  [ -e "$f" ] || continue                       # deleted in the working tree
  case "$f" in workspaces/*) [ "$f" = workspaces/README.md ] || continue;; reviews/*) continue;; esac
  mkdir -p "$DEST/$(dirname "$f")"; cp -p "$f" "$DEST/$f"
done
# Guard: nothing workspace-specific may leak. Pass your own names, e.g. EXPORT_DENY='ClientA|ProjectB'.
if grep -rIl --exclude-dir=node_modules --exclude=export-harness.sh -E "${EXPORT_DENY:-SYSTEM_DESIGN_CHALLENGE}" "$DEST" >/dev/null 2>&1; then
  echo "Refusing: workspace-specific text found in the export:" >&2
  grep -rIn --exclude-dir=node_modules --exclude=export-harness.sh -E "${EXPORT_DENY:-SYSTEM_DESIGN_CHALLENGE}" "$DEST" >&2 | head -20
  exit 1
fi
git -C "$DEST" init -q
echo "Exported $(cd "$DEST" && git ls-files --others --exclude-standard | wc -l | tr -d ' ') files to $DEST (fresh repo, nothing committed)."
echo "Next: cd $DEST && npm install && npm run sync && npm test"
