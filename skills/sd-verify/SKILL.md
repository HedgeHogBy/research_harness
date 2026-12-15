---
name: sd-verify
description: Cross-vendor Chain-of-Verification of research claims — each track's claims are checked blind by the other vendor. Resumable — skips finished checks. Use after sd-research, or again after a quota pause.
argument-hint: "[track-id] [--force]"
---
# sd-verify
Run dir: `D=$(npm run -s sd -- dir)`; paths below are relative to `$D/`. Workspace, brief and assessment paths: `CONTEXT.md` (refresh with `npm run -s sd -- ws`).

0. **Lite mode:** if `npm run -s sd -- mode` prints `lite`, there is no verify stage: say so and stop.
1. `npm run -s sd -- pending` → the jobs under "verify pending" (`<track>.<checker>`), or only the given track's jobs. A job is finished only if `verify/<track>.<checker>.jsonl.done` exists and its `claims=` hash matches the current claims, so re-researching a track, importing a report or editing a claim makes the job pending again; `--force` re-runs the given track.
2. For each track with pending jobs: `npm run -s sd -- blind <track>` → writes `verify/input/<track>.<checker>.jsonl` (id, claim, type, source only — no producer reasoning) and prints, per checker vendor, the input and out-file.
3. For each pending job, write `$D/raw/prompt-verify-<track>-<checker>.md`: "Verify every claim in verify/input/<track>.<checker>.jsonl. Write one verdict per claim to verify/<track>.<checker>.jsonl." Then dispatch on the **checker** vendor (never the producer's):
   `bash scripts/dispatch.sh <checker> verifier "$D/raw/prompt-verify-<track>-<checker>.md" "$D/verify/<track>.<checker>.jsonl" --web --files "$D/verify/input/<track>.<checker>.jsonl" --validate verify:<track>`
   Run jobs in the background in parallel, then wait.
4. Exit codes: `0` done · `5` invalid → re-dispatch once with errors appended · `3` quota → stop that vendor's jobs, leave them pending, report when to re-run (**never** fall back to the producer's vendor) · `1` → report.
5. Finish with `npm run validate -- verify` (passes only when every job is done and every claim has exactly one verdict). Print verdict counts per track and list `contradicted` claims.
