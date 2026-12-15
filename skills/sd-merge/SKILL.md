---
name: sd-merge
description: Merge verified claims into ledger, conflicts, open questions, the pre-architecture pack and presentation-slot scoring. Use after sd-verify; ends at a human gate where the human picks the slots.
---
# sd-merge
Run dir: `D=$(npm run -s sd -- dir)`; paths below are relative to `$D/`. Workspace, brief and assessment paths: `CONTEXT.md` (refresh with `npm run -s sd -- ws`). **Same-vendor worker:** in Claude Code launch subagent `sd-<role>` (Agent tool); in Codex run `bash scripts/dispatch.sh codex <role> …` (fresh process). **Opposite-vendor worker:** `bash scripts/dispatch.sh <vendor> <role> <prompt-file> <out-file> [--web] [--files a,b]`.

1. Require `npm run validate -- research` and `npm run validate -- verify` to pass (all tracks and checks done); otherwise stop and point to `npm run sd -- pending`.
   In lite mode the verify check passes trivially; tell the merger there are no verdicts, so every claim counts as unverified and its confidence must be carried into the ledger.
2. Launch role `merger` (Claude Opus) with `tracks/*`, the verdict files printed by `npm run -s sd -- verdicts` (name them in the prompt; other files in `verify/` are outdated or inputs), `intake/*`, brief, assessment.
3. `npm run validate -- merge`, then `npm run validate -- intake` (the merger edits `intake/assumptions.yaml`).
4. Print `design/slot-selection.md` recommendations and top conflicts. **Stop.** Human fills `## Human decision` in `design/slot-selection.md`, reads the ledger, then `npm run sd -- approve merge`.
