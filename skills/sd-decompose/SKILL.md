---
name: sd-decompose
description: Split the brief into 5–8 research tracks with mandates, vendor assignment and effort. Use after sd-intake; ends at a human gate.
---
# sd-decompose
Run dir: `D=$(npm run -s sd -- dir)`; paths below are relative to `$D/`. Workspace, brief and assessment paths: `CONTEXT.md` (refresh with `npm run -s sd -- ws`). **Same-vendor worker:** in Claude Code launch subagent `sd-<role>` (Agent tool); in Codex run `bash scripts/dispatch.sh codex <role> …` (fresh process). **Opposite-vendor worker:** `bash scripts/dispatch.sh <vendor> <role> <prompt-file> <out-file> [--web] [--files a,b]`.

1. Launch role `decomposer` (Claude Opus; in lite mode tell it: 3–4 tracks, effort small) with inputs: brief, assessment, `intake/*`, `templates/mandate.md`, seed tracks (workspace `seed-tracks.md`, else `templates/seed-tracks.md`).
2. `npm run validate -- decompose` (includes: every requirement id is mapped to a track or listed under "Not researched").
3. Print `tracks/README.md` and any Deep Research prompts. **Stop.** Tell the human to review/edit mandates and approve with `npm run sd -- approve decompose`.
