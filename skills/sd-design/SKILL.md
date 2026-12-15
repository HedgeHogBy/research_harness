---
name: sd-design
description: Draft architecture options, ADRs (Proposed), diagrams and three-lens explanations for the chosen slots, then run estimates. Use after the merge gate; ends at a human gate where the human accepts ADRs.
---
# sd-design
Run dir: `D=$(npm run -s sd -- dir)`; paths below are relative to `$D/`. Workspace, brief and assessment paths: `CONTEXT.md` (refresh with `npm run -s sd -- ws`). **Same-vendor worker:** in Claude Code launch subagent `sd-<role>` (Agent tool); in Codex run `bash scripts/dispatch.sh codex <role> …` (fresh process). **Opposite-vendor worker:** `bash scripts/dispatch.sh <vendor> <role> <prompt-file> <out-file> [--web] [--files a,b]`.

1. Require `gates/merge.approved` and a filled `## Human decision` in `design/slot-selection.md`.
2. Run `npm run estimate` so the architect sees current numbers.
3. Launch role `architect` (Claude Opus).
4. Run the `sd-estimate` skill (new calc inputs may have been proposed).
5. `npm run validate -- design` (includes: every requirement id has a filled row in `design/coverage.md`), then `npm run validate -- intake` (the architect adds entries to `intake/assumptions.yaml`).
6. **Stop.** Human edits ADRs and sets `Status: Accepted` (or Rejected) on each, then `npm run sd -- approve design`.
