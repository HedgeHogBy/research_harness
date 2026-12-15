---
name: sd-redteam
description: Fresh-process adversarial review (Codex) of the accepted design and slot choice, producing ranked findings and likely interviewer questions. Use after the design gate.
---
# sd-redteam
Run dir: `D=$(npm run -s sd -- dir)`; paths below are relative to `$D/`. Workspace, brief and assessment paths: `CONTEXT.md` (refresh with `npm run -s sd -- ws`). **Same-vendor worker:** in Claude Code launch subagent `sd-<role>` (Agent tool); in Codex run `bash scripts/dispatch.sh codex <role> …` (fresh process). **Opposite-vendor worker:** `bash scripts/dispatch.sh <vendor> <role> <prompt-file> <out-file> [--web] [--files a,b]`.

1. Require `gates/design.approved`.
2. Launch role `red-team` on **codex** (fresh process, `--web`) with the brief, `design/*`, `merge/pack/*`, `merge/conflicts.md`, and `deck/deck.md` if it exists → `redteam/findings.md`.
3. `npm run validate -- redteam`. Print the top 10 findings. Offer to turn H/H findings into ADR edits (human decides).
