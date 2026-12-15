---
name: sd-prototype
description: Optional ≤90-minute synthetic-data proof for the chosen deep dive (e.g. geo query latency, cache hit rate, alert fan-out, record matching precision/recall) to produce one credible slide. Use only if time allows after the design gate.
---
# sd-prototype
Run dir: `D=$(npm run -s sd -- dir)`; paths below are relative to `$D/`. Workspace, brief and assessment paths: `CONTEXT.md` (refresh with `npm run -s sd -- ws`). **Same-vendor worker:** in Claude Code launch subagent `sd-<role>` (Agent tool); in Codex run `bash scripts/dispatch.sh codex <role> …` (fresh process). **Opposite-vendor worker:** `bash scripts/dispatch.sh <vendor> <role> <prompt-file> <out-file> [--web] [--files a,b]`.

1. Read the chosen deep dive in `design/slot-selection.md`. Propose ONE measurable question the prototype answers and the metric; get the human's OK.
2. Build under `prototype/` with synthetic data only (no real records), smallest stack that answers it (SQL/Postgres, a Python or TS script). Hard stop at 90 minutes.
3. Write `prototype/RESULT.md`: question, setup, data size, metric results, what it does NOT prove. Add each result number the deck needs to `intake/assumptions.yaml` as an assumption with a `calc_input` (`source: research`, `rationale: measured, prototype/RESULT.md:NN`), then run `npm run estimate` and `npm run validate -- intake`; slides cite it as `<!-- src: assumption:A<n> -->`. Do not add it as a claim: in full mode a claim without a cross-vendor verdict cannot support a slide.
