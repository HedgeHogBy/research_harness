@AGENTS.md

## Claude Code specifics
- Skills are `/sd-*` (linked into `.claude/skills/` by `npm run sync`); role subagents are `sd-<role>` in `.claude/agents/`.
- **Research and verify workers always go through `scripts/dispatch.sh`** (fresh process on either vendor), never in-session subagents: dispatch writes the `.done` completion markers, detects quota precisely, and leaves resumable state if this session dies. Run several dispatches in the background and wait for all.
- Single-step roles (decomposer, merger, architect, deck-writer) may run as subagents `sd-<role>` or via dispatch; if this session is interrupted, just re-run the skill.
- Resume after any interruption with `npm run sd -- pending`, then re-run the same skill: finished tracks/checks are skipped.
- Model priority: Opus only for decomposer, merger, architect. Everything else Sonnet or Codex.
- Before ending any skill, run `npm run validate -- <stage>` and fix or report errors.
