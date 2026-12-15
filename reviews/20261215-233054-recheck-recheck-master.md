# Recheck: recheck-master

**Verdict — block.** Finding 3 is partly fixed. A researcher can still produce a row that passes validation and is silently deleted by the next import.  
The marker-publication and workspace-context fixes hold on inspection. Tests, smoke, and dispatch were not run.

## ⚠ Deviations from AGENTS.md

- **[H] code · P1** requires a rerun to overwrite only its own outputs. Research validation checks the row’s self-reported vendor at `scripts/validate.ts:221`. A researcher-written `-x007` labeled `chatgpt-dr` passes that check and is dropped by `ownRows.filter((r) => !isImport(r))` at `scripts/sd.ts:145`. Require native IDs and the dispatched vendor when validating fresh researcher output. For existing runs, establish which rows came from an earlier import before replacing them.
- **[M] code · P3** requires cross-vendor verification in full mode. The completeness check at `scripts/validate.ts:264` uses `isVerified(c.track, opposite(c.producer_vendor))` before reporting a missing verdict. A claim that names the wrong track can therefore escape the check. Validate the track field against its containing directory and require a verdict for every claim in each current checker job.

## Findings

| # | Severity | Finding | Status | Evidence |
|---|---|---|---|---|
| 1a | H | Import after researcher quota could create an external-only track. | **fixed** | `scripts/sd.ts:130` checks both inputs before writing: `for (const p of [ownPath, extPath]) if (!exists(runDir(p)) \|\| !isDone(p)) throw`. |
| 1b | H | The research skill could mark a failed researcher’s track complete. | **fixed** | `skills/sd-research/SKILL.md:18` says a failed track “stays pending: never import into it or mark it done.” |
| 2 | H | A slide could explicitly cite a claim whose supporting verdict had expired. | **fixed** | `scripts/validate.ts:39` reads `currentVerdictFiles()`. `scripts/validate.ts:299` selects `v.verdict === "supported" \|\| v.verdict === "partially"`, and `scripts/validate.ts:311` checks `kind === "claim" ? supported.has(val)`. |
| 3 | H | Import could silently delete native research. | **partly fixed** | `scripts/lib.ts:127` defines native as `r.producer_vendor === "claude" \|\| r.producer_vendor === "codex"`. This catches `-x007` labeled `claude`. The same researcher output labeled `chatgpt-dr` passes `claimIdProblem(id, r` at `scripts/validate.ts:221` and is removed by `ownRows.filter((r) => !isImport(r))` at `scripts/sd.ts:145`. |
| 4 | H | Regression cleanup could delete a caller’s existing run. | **fixed** | `scripts/regression.sh:8` obtains `TMP` from `mktemp -d` and installs `trap 'rm -rf "$TMP"' EXIT`. Line 9 places the test workspace at `SD_WORKSPACE="$TMP/ws"`. |
| 5 | H | Spaces in an external workspace path broke the estimator command. | **fixed** | `skills/sd-estimate/SKILL.md:10` passes `"$D/raw/prompt-estimator-critic.md" "$D/design/estimate-critique.md"` and quotes the complete `--files` argument. |
| 6 | M | Fixture dispatch overwrote the checkout’s active context. | **fixed** | `scripts/dispatch.sh:59` calls `"$TSX" scripts/sd.ts context`. Its handler at `scripts/sd.ts:311` only calls `process.stdout.write(contextText())`. |
| 7 | M | Merge received obsolete verdict files for a retired checker. | **fixed** | `skills/sd-merge/SKILL.md:10` selects “the verdict files printed by `npm run -s sd -- verdicts`”. The filter at `scripts/lib.ts:153` calls `isVerified(t, c)`, whose `return !!input &&` guard at line 150 excludes retired checkers. |
| 8 | M | Dispatch could report success after hashing or marker publication failed. | **fixed** | `scripts/dispatch.sh:51` requires `^[0-9a-f]{16}$`. At `scripts/dispatch.sh:108`, `date -u +%FT%TZ &&` gates the remaining write, then `mv -f "$OUT.done.tmp" "$OUT.done"` publishes the marker. Line 109 exits on failure. |
| N1 | M | Dispatch could direct a worker to another workspace’s brief. | **fixed** | `scripts/dispatch.sh:61` tells the worker to “take the brief, run and citation paths from” the embedded description and explicitly says “Do not open the CONTEXT.md file”. |

## New problems

| # | Severity | Finding | Evidence | Fix |
|---|---|---|---|---|
| N2 | M | Full-mode verify can pass with a missing verdict. For example, a claim stored in `t1` can declare `track: "t2"`. If the `t1` checker omits it but completes the other rows, the final check looks for a `t2` marker and skips the missing verdict when that marker is absent. | `scripts/validate.ts:26` accepts `track: z.string()`. The per-worker check at `scripts/validate.ts:260` ends with `if (ONLY) return`. The stage check at `scripts/validate.ts:264` reports a missing verdict only `if (isVerified(c.track, opposite(c.producer_vendor)) && !seen.has(c.id))`. | Reject mismatched track fields during research validation. Compare each checker’s verdict IDs with the expected IDs from its blinded input before publishing its marker. |
| N3 | M | An extraction with a valid ID and vendor but invalid claim content can replace previously valid imported rows while `claims.jsonl.done` remains present. An interruption before the next validation leaves invalid research marked complete. | `scripts/sd.ts:139` checks `claimIdProblem(track, r)`. After the track and duplicate-ID checks, `scripts/sd.ts:148` publishes with `renameSync(tmp, runDir(ownPath))`. `skills/sd-research/SKILL.md:18` directs validation afterward: “then `npm run validate -- research --track <id>`.” | Validate the complete candidate file against the research schema before renaming it. A rejected extraction should leave the last validated file and its marker intact. |

CONTRACT_DEVIATIONS: code=2 spec=0 doc=0 high=1