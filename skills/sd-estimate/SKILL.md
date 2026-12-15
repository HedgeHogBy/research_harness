---
name: sd-estimate
description: Run the deterministic capacity/cost calculator from assumptions.yaml and get a Codex critique of its inputs. Use whenever assumptions change or before the deck.
---
# sd-estimate
Run dir: `D=$(npm run -s sd -- dir)`; paths below are relative to `$D/`. Workspace, brief and assessment paths: `CONTEXT.md` (refresh with `npm run -s sd -- ws`). **Same-vendor worker:** in Claude Code launch subagent `sd-<role>` (Agent tool); in Codex run `bash scripts/dispatch.sh codex <role> …` (fresh process). **Opposite-vendor worker:** `bash scripts/dispatch.sh <vendor> <role> <prompt-file> <out-file> [--web] [--files a,b]`.

1. `npm run estimate` → `design/estimates.md` (every number traced to assumption ids; missing inputs listed).
2. Launch role `estimator-critic` on **codex** with `intake/assumptions.yaml`, `design/estimates.md`, `merge/pack/workload-scenarios.md` → `design/estimate-critique.md`.
3. Show the critique's proposed YAML edits; apply only the ones the human accepts, then re-run step 1.
Never state a number that is not in `design/estimates.md`.
