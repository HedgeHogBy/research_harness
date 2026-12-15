#!/usr/bin/env bash
# Render design/diagrams/*.mmd -> deck/img/*.svg (mermaid-cli, optional) and export deck.pdf + deck.pptx (Marp).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
TSX="$ROOT/node_modules/.bin/tsx"
D="$("$TSX" scripts/sd.ts dir)"; THEME="$("$TSX" scripts/sd.ts theme)"
mkdir -p "$D/deck/img"
# A workspace may ship its own mermaid-config.json next to its theme; otherwise use the harness default.
MCFG="$(dirname "$THEME")/mermaid-config.json"; [ -f "$MCFG" ] || MCFG=templates/mermaid-config.json
for m in "$D"/design/diagrams/*.mmd; do
  [ -e "$m" ] || continue
  n="$(basename "$m" .mmd)"
  if perl -e 'alarm shift; exec @ARGV' 180 npx -y @mermaid-js/mermaid-cli@11 -q -i "$m" -o "$D/deck/img/$n.svg" -b transparent -c "$MCFG" >/dev/null 2>&1; then echo "diagram $n.svg"
  else echo "WARN: mermaid render failed for $n (deck will show a missing image)" >&2; fi
done
MARP="$ROOT/node_modules/.bin/marp"
# Marp turns every non-directive HTML comment into presenter notes, so render from a copy without the <!-- src: … -->
# citation comments (kept in deck.md for validation) and without the "notes:" label: presenter notes then hold only the talk.
RENDER="$D/deck/.deck.render.md"; trap 'rm -f "$RENDER"' EXIT
perl -0pe 's/[ \t]*<!--\s*src:.*?-->//gs; s/<!-- notes:[ \t]*\n?/<!--\n/g' "$D/deck/deck.md" > "$RENDER"
# --no-stdin: Marp otherwise waits for stdin when it is not a terminal (the cause of earlier "hangs"). Cap at 120 s, retry once.
marp_out() { local out="$1"; shift
  for a in 1 2; do
    perl -e 'alarm shift; exec @ARGV' 120 "$MARP" "$RENDER" --theme-set "$THEME" --allow-local-files --html --no-stdin -o "$out" "$@" < /dev/null && return 0
    echo "WARN: marp export to $out failed or timed out (attempt $a)" >&2
  done; return 1; }
marp_out "$D/deck/deck.pdf" --pdf-notes
marp_out "$D/deck/deck.pptx" || echo "WARN: pptx export failed" >&2
ls -la "$D/deck" | grep -E "deck\.(pdf|pptx)"
"$TSX" scripts/presenter-guide.ts || echo "WARN: presenter guide not regenerated" >&2
