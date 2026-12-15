---
name: sd-intake
description: Start or refresh a run — extract requirements with brief line refs, merge the assessment and any interviewer answers into requirements, assumptions, questions and a difficulty map. Use at the start, or after pasting an interviewer reply.
---
# sd-intake
Run dir: `D=$(npm run -s sd -- dir)`; paths below are relative to `$D/`. Workspace, brief and assessment paths: `CONTEXT.md` (refresh with `npm run -s sd -- ws`). **Same-vendor worker:** in Claude Code launch subagent `sd-<role>` (Agent tool); in Codex run `bash scripts/dispatch.sh codex <role> …` (fresh process). **Opposite-vendor worker:** `bash scripts/dispatch.sh <vendor> <role> <prompt-file> <out-file> [--web] [--files a,b]`.

1. If `npm run -s sd -- dir` fails: create the workspace (`npm run sd -- init <name>`, then paste the brief into its `brief.md`) and/or the run (`npm run sd -- new <run-id>`).
2. Read the brief (with line numbers), the assessment if the workspace has one (paths in `CONTEXT.md`), and `intake/interviewer-answers.md` if present.
3. Write `intake/requirements.md`: **one line per requirement**, each with a stable id and a brief line ref, grouped by the brief's own sections:
   `- **R01** [FR] Search with filters for price, location and type — brief.md:26`
   Tags: `[FR]` functional, `[DI]` data integration, `[NFR]` non-functional, `[TC]` constraint, `[DC]` key design challenge. Every bullet between the workspace's `requirements_section` headings in the brief must be cited by at least one requirement (the validator checks this); split multi-part bullets (e.g. several scale numbers in one bullet) into separate ids.
4. Write `intake/assumptions.yaml`: a YAML list. Carry over the assessment's assumptions and stated defaults (if there is an assessment), then add your own, each `{id, statement, rationale, impact_if_wrong, confidence: high|medium|low, source: brief|assessment|research|interviewer, status: assumed|confirmed|overridden}`. Add `calc_input: {name, value, unit}` entries for the calculator (see the header of the workspace `estimate.formulas.ts`, default `templates/estimate.formulas.ts`, for the input names; add formulas there when a needed estimate is missing; mark guessed values `confidence: low`). Interviewer answers override defaults → `status: confirmed|overridden`.
5. Write `intake/questions.md`: the clarification questions with status (sent/answered/unanswered) + questions the presentation must answer.
6. Run `npm run estimate` and write `intake/difficulty-map.md`: requirements ranked by how hard they are given the numbers, using only brief evidence and estimate outputs; say what is hard vs. only looks hard. Flag where assessment and brief disagree.
7. `npm run validate -- intake`. If interviewer answers changed anything, list affected assumption ids, estimates and ADRs at the top of `intake/questions.md`.
