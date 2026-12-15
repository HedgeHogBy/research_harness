---
name: sd-deck
description: Build the Marp presentation (core + backup slides with speaker notes) and render PDF/PPTX. Use after sd-redteam.
argument-hint: "[--force]"
---
# sd-deck
Run dir: `D=$(npm run -s sd -- dir)`; paths below are relative to `$D/`. Workspace, brief and assessment paths: `CONTEXT.md` (refresh with `npm run -s sd -- ws`). **Same-vendor worker:** in Claude Code launch subagent `sd-<role>` (Agent tool); in Codex run `bash scripts/dispatch.sh codex <role> …` (fresh process). **Opposite-vendor worker:** `bash scripts/dispatch.sh <vendor> <role> <prompt-file> <out-file> [--web] [--files a,b]`.

1. Launch role `deck-writer` (Claude Sonnet) → `deck/deck.md`.
2. `npm run validate -- deck` (every slide number must trace to an estimate, brief line, assumption or supported claim; every requirement has a Deck entry in `design/coverage.md`). The deck writer has no shell, so you run this: fix small errors yourself or re-launch `deck-writer` with the error list, and repeat until it passes.
3. **Audience review** (skip in lite mode: `npm run -s sd -- mode` prints `lite`; go to step 5) (fresh reviewers, split across vendors; the deck writer is Claude, so two of three run on Codex). Skip a persona whose `deck/audience-review-<p>.md.done` exists, unless this skill was called with `--force` (use it after big deck changes). Check this yourself: `dispatch.sh` has no `--force` and always re-runs what you launch. For each remaining persona write `$D/raw/prompt-audience-<p>.md` ("Your persona is <PO|Eng|CTO>. Review the deck as described in your role.") and dispatch in parallel, in the background:
   - `bash scripts/dispatch.sh codex  audience-reviewer "$D/raw/prompt-audience-po.md"  "$D/deck/audience-review-po.md"  --files "$D/deck/deck.md,$D/deck/audience-balance.md,$D/design/coverage.md"`
   - `bash scripts/dispatch.sh claude audience-reviewer "$D/raw/prompt-audience-eng.md" "$D/deck/audience-review-eng.md" --files …same…`
   - `bash scripts/dispatch.sh codex  audience-reviewer "$D/raw/prompt-audience-cto.md" "$D/deck/audience-review-cto.md" --files …same…`
   On quota, skip that persona and say so; the deck is still usable.
4. Show the three Verdicts and Must-fix lists. Re-launch `deck-writer` once to apply must-fix items the human agrees with (it reads the reviews), then `npm run validate -- deck` again.
5. `npm run deck` → renders `design/diagrams/*.mmd` to `deck/img/*.svg`, exports `deck/deck.pdf` + `deck/deck.pptx`, and regenerates `deck/presenter-guide.md` from the notes.
   **Look at every slide** before handing over: render PNGs from a copy of `deck.md` without `<!-- src: -->` comments, saved in `$D/deck/` so image paths still work and deleted afterwards (`node_modules/.bin/marp <copy> --theme-set <theme css> --html --allow-local-files --no-stdin --images png -o <scratch>/slide.png`) and open them. Fix wrapped headlines, overflow, empty half-slides and unreadable diagrams; re-run `npm run validate -- deck` and `npm run deck` after any fix.
   **Editing an existing deck** (the human asks for clearer slides, a split, a new divider): keep the speaker-note wording unless asked, keep each section's minutes, follow the deck-writer rules for slide content, visual building blocks and notes format (`• ` beats, `If asked:` + `→` answer), and renumber the backup index, "backup <n>" and "page <n>" references whenever page positions change.
6. Print `deck/audience-balance.md`. Remind the human: cut slides down to what they will actually say; rehearse out loud with a timer; the reviewers' "Questions I'd ask" feed `/sd-qa-drill`.
