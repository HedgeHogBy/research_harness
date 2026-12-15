#!/usr/bin/env bash
# Link the single-source skills/ and agents/ into each tool's expected locations (idempotent).
#   Claude Code: .claude/skills/<skill>/  and  .claude/agents/sd-<role>.md
#   Codex:       .agents/skills/<skill>/  (repo-level skills; reads AGENTS.md automatically)
#   --user:      also link skills into ${CODEX_HOME:-~/.codex}/skills (if repo-level discovery is unavailable)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
mkdir -p .claude/skills .claude/agents .agents/skills
for d in skills/*/; do
  n="$(basename "$d")"
  ln -sfn "../../skills/$n" ".claude/skills/$n"
  ln -sfn "../../skills/$n" ".agents/skills/$n"
  echo "skill  $n -> .claude/skills/$n, .agents/skills/$n"
done
for f in agents/*.md; do
  n="$(basename "$f" .md)"
  ln -sfn "../../agents/$n.md" ".claude/agents/sd-$n.md"
  echo "agent  $n -> .claude/agents/sd-$n.md"
done
if [ "${1:-}" = "--user" ]; then
  U="${CODEX_HOME:-$HOME/.codex}/skills"; mkdir -p "$U"
  for d in skills/*/; do n="$(basename "$d")"; ln -sfn "$ROOT/skills/$n" "$U/$n"; echo "user   $n -> $U/$n"; done
fi
echo "Codex roles run via scripts/dispatch.sh (role file prepended); Claude roles also available as subagents sd-<role>."
