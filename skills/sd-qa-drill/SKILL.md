---
name: sd-qa-drill
description: Interactive graded Q&A rehearsal with interview-panel personas, one question at a time. Use in the evening before the interview.
---
# sd-qa-drill
Run dir: `D=$(npm run -s sd -- dir)`; paths below are relative to `$D/`. Workspace, brief and assessment paths: `CONTEXT.md` (refresh with `npm run -s sd -- ws`). **Same-vendor worker:** in Claude Code launch subagent `sd-<role>` (Agent tool); in Codex run `bash scripts/dispatch.sh codex <role> …` (fresh process). **Opposite-vendor worker:** `bash scripts/dispatch.sh <vendor> <role> <prompt-file> <out-file> [--web] [--files a,b]`.

Act as role `interviewer` **in this session** (it is interactive; do not dispatch). Pick n = next free number for `qa/drill-<n>.md`. Alternate vendors between drills: drill 1 in Claude Code, drill 2 in Codex.
Ask one question, wait for the human's answer, grade, follow up once if ≤3, give the model answer, append to the file. Tag every question with its `Persona:` and score it. After 15 questions write the `## Score by persona` table, name the weakest persona and the 3 topics to rehearse. Use the audience reviewers' "Questions I'd ask" and weight the next drill toward the weakest persona. Then `npm run validate -- qa`.
