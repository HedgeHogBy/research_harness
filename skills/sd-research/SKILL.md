---
name: sd-research
description: Run isolated research workers for one or all tracks in parallel, alternating Claude and Codex, producing cited claims. Resumable — skips finished tracks. Use after the decompose gate is approved, or again after a quota pause.
argument-hint: "[track-id] [--force]"
---
# sd-research
Run dir: `D=$(npm run -s sd -- dir)`; paths below are relative to `$D/`. Workspace, brief and assessment paths: `CONTEXT.md` (refresh with `npm run -s sd -- ws`).

1. Require `gates/decompose.approved` (else stop and say so).
2. `npm run -s sd -- pending` → the tracks to run are those under "research pending" (or just the given track). A track is finished only if `tracks/<id>/claims.jsonl.done` exists. With `--force`, run the given track even if done.
3. For each track to run, write a prompt file `$D/raw/prompt-research-<id>.md` containing: "Your mandate is tracks/<id>/mandate.md. Write tracks/<id>/claims.jsonl and tracks/<id>/notes.md." Then launch **every** worker through dispatch (fresh process, both vendors, so completion markers and quota handling apply):
   `bash scripts/dispatch.sh <vendor from mandate> researcher "$D/raw/prompt-research-<id>.md" "$D/tracks/<id>/claims.jsonl" --web --files "$D/tracks/<id>/mandate.md" --validate research:<id>`
   Start all of them in the background at once, then wait for all.
4. Handle exit codes per track:
   - `0` done. `5` invalid output → re-dispatch once with the validation errors (printed, also in `raw/*.validate.txt`) appended to the prompt file.
   - `3` quota → **stop launching more on that vendor**; let other tracks finish. Report which tracks are pending and to re-run `/sd-research` after the window resets (finished tracks are skipped automatically).
   - `1` failed twice → report it; the human decides (re-run, or fix by hand then `npm run sd -- done tracks/<id>/claims.jsonl`).
5. Deep Research imports: if `tracks/<id>/external/` has pasted reports and `tracks/<id>/claims.external.jsonl.done` does not exist, dispatch role `claim-extractor` on the vendor opposite to the report's producer, out-file `$D/tracks/<id>/claims.external.jsonl`, `--web` (it opens the cited sources), `--files` the mandate and the report files. Then, for every track that has **both** `claims.jsonl.done` and `claims.external.jsonl.done` (also when it was extracted in an earlier run): `npm run sd -- import <id>` (copies the imported claims into `claims.jsonl`; safe to repeat, and needed again after a `--force` re-run), then `npm run validate -- research --track <id>`. A track whose researcher failed or hit quota stays pending: never import into it or mark it done. If `import` or the validation rejects imported rows (`-x…` ids), run `npm run sd -- undone tracks/<id>/claims.external.jsonl`, dispatch the extractor once more with the errors appended, and import again; if it still fails, report it and stop before `/sd-verify`. Do this before `/sd-verify`; if the track was already verified, its affected checks become pending again.
6. Finish with `npm run validate -- research` (passes only when every track is done) and print per-track claim counts by type plus `npm run -s sd -- pending`.
