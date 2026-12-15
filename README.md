# Research harness

A small set of **skills and agents for Claude Code and Codex CLI** that turns a research brief (the default pipeline is tuned for system-design questions) into:

1. verified research (cited claims, fact-checked by the *other* vendor),
2. a design whose decisions **you** make (agents draft, you accept),
3. a timed Marp deck with backup slides, plus a graded Q&A rehearsal,
4. **and protects the time to rehearse it** (a time budget that warns when research or tooling eats the window).

Skills and agents are Markdown; the only code is a few hundred lines of scripts. The harness code holds **no subject content**: each research subject lives in its own **workspace**, either inside this repo (`workspaces/<name>/`, committed under a strict ignore policy) or in any **external folder** you pick. `sd-` = **s**ystem **d**esign; it only namespaces the skills and agents.

> Lesson this harness is built around: the panel judges whether you *own* the material, not how complete it is. A full pipeline can consume the whole prep window. Use **lite mode** for short windows and respect the time budget in `npm run status`.

---

## Workspaces

```text
workspaces/<name>/             # npm run sd -- init <name> [--lite] [--dir <external folder>]
  workspace.yaml               # title, brief path, mode (full|lite), prep_hours, started_at, deck sections, panel, defaults
  brief.md                     # the brief, verbatim; cited as brief.md:NN
  assessment.md                # optional: your first take (assumptions, defaults, open questions)
  estimate.formulas.ts         # calculator formulas (generic ones copied from templates/; add domain formulas here)
  seed-tracks.md               # optional: overrides templates/seed-tracks.md
  runs/<run-id>/               # all pipeline outputs
```

`workspaces/CURRENT` names the active workspace (`npm run sd -- use <name|path>`); `SD_WORKSPACE=<path>` and `SD_RUN=<id>` override.

### External workspaces (output outside the repo)

Research output can go to any folder instead of `workspaces/`:

```bash
npm run sd -- init my-topic --dir ~/Documents/research
```

That creates `~/Documents/research/my-topic/` (with its own `.gitignore` carrying the same policy) and stores its absolute path in `workspaces/CURRENT`. To make an external folder the default parent for every `init`/`use <name>`, set `SD_WORKSPACES_DIR=~/Documents/research`. Switch back and forth with `npm run sd -- use <name>` or `npm run sd -- use ~/Documents/research/my-topic`; `npm run sd -- ls` lists workspaces in both places.

`dispatch.sh` gives Claude and Codex workers write access to an external workspace automatically (`--add-dir`). For skills you run in an interactive Claude Code session, start it with `claude --add-dir <workspace path>` (or approve the write prompts). `npm run sd -- ws` regenerates `CONTEXT.md`, which tells every role where the brief, run and assessment are; `dispatch.sh` prepends it to every worker prompt.

### Full vs. lite mode

| | full | lite |
|---|---|---|
| Research | 5–8 tracks, both vendors | 3–4 small tracks |
| Verification | cross-vendor, blind | skipped (claims stay labeled unverified; the deck may cite any claim) |
| Audience reviewers | PO, Eng, CTO | skipped |
| Fits | ≥ 2 days of prep | ≤ 24 h of prep, or when the time budget turns red |

### Time budget

With `prep_hours` and `started_at` set, `npm run status` checks: research + merge done by **30%**, design accepted by **50%**, deck drafted by **65%**. The **last third is rehearsal only** (`/sd-qa-drill`, timed run-throughs). An overdue milestone prints a red "cut scope now" warning; milestones finished late show 🟠 with how late.

### What goes into git

Workspaces are committed in this repo, but only the human decisions and the verified knowledge. The root `.gitignore` applies this policy to every `workspaces/<name>/`:

| Commit (small text: decisions and knowledge) | Ignore (regenerable, bulky or sensitive) |
|---|---|
| `workspace.yaml`, brief, assessment, `estimate.formulas.ts` | `runs/*/raw/` (prompts and transcripts; they contain brief text) |
| `intake/`, `tracks/*/{mandate.md,claims.jsonl,notes.md}` | `runs/*/verify/input/` (blinded copies of claims) |
| `verify/*.jsonl` verdicts, `merge/`, `ledger.jsonl` | `deck/deck.pdf`, `deck/deck.pptx`, `deck/img/*.svg` (`npm run deck` rebuilds them) |
| `design/` (ADRs, options, `.mmd`, `estimates.md`), `gates/`, `redteam/`, `qa/` | `deck/presenter-guide.md` (generated from the speaker notes) |
| `deck/deck.md`, audience reviews, `*.done` markers (keep runs resumable) | `workspaces/CURRENT`, test workspaces `workspaces/_*/`, `.DS_Store` |

Want a frozen copy of the deck you presented? Attach the PDF to a git tag or release instead of committing binaries.

To publish the harness without any workspace content or old history: `npm run export -- <dest-dir>` copies it into a fresh repo and refuses if names you list in `EXPORT_DENY` (a regex) are found.

---

## How it works

```text
 you ──► sd-intake ──► sd-decompose ──[gate]──► sd-research ──► sd-verify ──► sd-merge ──[gate: pick slots]──►
         sd-design + sd-estimate ──[gate: accept ADRs]──► sd-redteam ──► sd-deck ──► sd-qa-drill
```

| Principle | What it means in practice |
|---|---|
| Files are the memory | Everything is written under the workspace's `runs/<run-id>/`. Re-run any step; it overwrites only its own outputs. |
| Context isolation | Each worker/checker is a fresh context: a Claude subagent or a fresh `codex exec` / `claude -p` process via `scripts/dispatch.sh`. |
| Cross-vendor verification | Claude's claims are checked by Codex and vice versa, blind to the producer's reasoning. The validator rejects same-vendor checks. |
| Claims, not prose | Research output is `claims.jsonl` (claim + source URL + verbatim quote). Prose and slides are built from verified claims. |
| Nothing silently dropped | Every brief requirement gets an id at intake and must be mapped to a research track, a design decision and a slide/backup/Q&A answer (or an explicit "out of scope: reason"); the validator enforces each step. |
| Audience-aware | Decisions (ADRs) are explained to all three personas; slides are *targeted*: each names its primary audience, and the mix is checked so PO, lead engineer and CTO each get their share of the 30 minutes. |
| Code does arithmetic | All capacity/cost numbers come from `scripts/estimate.ts` (formulas in the workspace); the deck validator rejects untraceable numbers. |
| Human gates | You approve after decompose, merge (presentation-slot choice) and design (ADR acceptance). |

---

## Prerequisites

- Node 22+ and `npm install` (already done once).
- **Claude Code** and **Codex CLI**, logged in with your subscriptions. Installed at `~/.local/bin/claude` and `~/.local/bin/codex`; `dispatch.sh` finds them even if not on PATH (override with `CLAUDE_BIN` / `CODEX_BIN`).
- Google Chrome (used by Marp for PDF export).

One-time setup and health check:

```bash
npm run sync
```

```bash
npm run smoke
```

`sync` links `skills/` and `agents/` into `.claude/` (Claude Code) and `.agents/skills/` (Codex). `smoke` makes one tiny call to each CLI and should print `PASS claude` and `PASS codex`.

---

## Running an investigation

Create a workspace (use `--lite` for a ≤24 h window, `--dir <folder>` to keep it outside the repo), paste the brief into its `brief.md`, review `workspace.yaml` (prep hours, deck sections, panel), then start a run:

```bash
npm run sd -- init acme --lite
```

```bash
npm run sd -- new acme
```

Then work **in Claude Code** from the repo root (skills also work in Codex as `$sd-…`/skill mentions). Check progress anytime:

```bash
npm run status
```

### 1. Intake: `/sd-intake`
Extracts every brief requirement as a numbered line (`R01`, `R02`, …) with its brief line ref (the validator fails if any brief requirement bullet is left without an id), merges your assessment (if any) into `intake/assumptions.yaml` with calculator inputs, runs a first estimate, and writes a **difficulty map** (what is hard vs. only looks hard).
**You:** sanity-check `intake/assumptions.yaml`, especially `calc_input` values marked `confidence: low`.
If the interviewer replies to your email, paste it verbatim into `<run>/intake/interviewer-answers.md` and re-run `/sd-intake`; it flags what changed.

### 2. Decompose: `/sd-decompose` → gate
Opus writes 5–8 research tracks (`tracks/<id>/mandate.md`, seeded from the workspace `seed-tracks.md` or `templates/seed-tracks.md`) covering every requirement id and every presentation-slot candidate, alternating vendors, with effort sized to decision impact. Some mandates include a **Deep Research prompt**.
**You:** edit mandates if needed, optionally paste each Deep Research prompt into ChatGPT/Claude/Gemini Deep Research, then approve:

```bash
npm run sd -- approve decompose
```

### 3. Research: `/sd-research [track] [--force]`
Isolated workers run in parallel, each a fresh `claude -p` or `codex exec` process via `dispatch.sh`, and write `tracks/<id>/claims.jsonl` + `notes.md`. A track counts as finished only when `claims.jsonl.done` exists; re-running skips finished tracks.
**You:** save Deep Research reports as files in `tracks/<id>/external/`; the skill converts them into claims.

### 4. Verify: `/sd-verify [track]` (full mode only)
Each claim goes to the opposite vendor with only `id/claim/type/source` (Chain-of-Verification). Verdicts land in one file per checker vendor, `verify/<track>.<claude|codex>.jsonl` (inputs in `verify/input/`). If the checker vendor is out of quota, those checks wait; they never fall back to the same vendor. Re-running skips finished checks. Verdicts count only for the claims they were made on: if a track is re-researched or its claims change, its checks become pending again.

### 5. Merge: `/sd-merge` → gate
Opus writes `merge/ledger.md`, `merge/conflicts.md` (dissent kept side by side), `merge/open-questions.md`, the **pre-architecture pack** (`merge/pack/`: scope, glossary, source capabilities, quality/freshness definition, workload scenarios) and `design/slot-selection.md` scoring every HLA / deep-dive / scaling option.
**You:** read the ledger and conflicts, fill in `## Human decision` in `design/slot-selection.md`, then:

```bash
npm run sd -- approve merge
```

### 6. Design: `/sd-design` (+ `/sd-estimate`) → gate
Opus drafts `design/options.md`, the requirement coverage matrix `design/coverage.md` (every R-id → tracks → ADR/diagram/assumption or "out of scope: reason"), ADRs (`design/adr/NNN-*.md`, `Status: Proposed`), Mermaid diagrams and `design/three-lenses.md` (PO / lead engineer / CTO). `/sd-estimate` regenerates `design/estimates.md` and asks Codex to critique the inputs.
**You:** edit ADRs and set `Status: Accepted` (or `Rejected`); apply estimate critiques you agree with; then:

```bash
npm run sd -- approve design
```

### 7. Red team: `/sd-redteam`
A fresh Codex process attacks the accepted design (SPOFs, silent failures, outages, peak load, cost, compliance, lock-in, rollout, slot choice) → `redteam/findings.md` with the top 10 likely questions.

### 8. Deck: `/sd-deck`
Writes `deck/deck.md` on the brief's clock: **core slides timed to the brief's sections** (`workspace.yaml` `deck.sections`, default HLA 8 · Deep dive 15 · Scaling 7 min; max 12 core) (each slide tagged `Section:`; framing sits in the HLA's first minutes, decisions and failure modes inside the deep dive, a ~1-min close inside scaling), plus an **iceberg backup appendix**: up to 15 slides ranked by likelihood of being asked (non-chosen options, red-team and audience-reviewer questions, build/buy and estimate sheets) behind a `# Backup` index slide listing each backup's page number so you can jump to it in Q&A. Speaker notes carry timing and the "level deeper" answer; fills the Deck column of `design/coverage.md` (slide, backup, prepared Q&A answer, or "not presented: reason"), validates that every number is traceable, every requirement has a Deck entry, and every core slide names its primary audience (`Audience: PO|Eng|CTO`, or `all` for the few slides everyone must follow) with a takeaway line for that audience only; writes `deck/audience-balance.md` (minutes per persona; warns below ~20%). In full mode, three fresh **audience reviewers** read the deck as the customer's PO, lead engineer and CTO (two on Codex, one on Claude) → `deck/audience-review-<po|eng|cto>.md` with must-fix items and the questions each would ask; the deck writer applies the fixes you agree with, and renders `deck/deck.pdf` + `deck/deck.pptx`. Re-render after manual edits:

```bash
npm run deck
```

**You:** cut slides down to what you will actually say; rehearse out loud with a timer.

### 9. Q&A drill: `/sd-qa-drill`
Interactive: CTO, lead engineer, PO and panel-reviewer personas (the panel comes from `workspace.yaml`) ask 15 questions one at a time (seeded from the audience reviewers' questions), grade your typed answers, follow up on weak ones → `qa/drill-<n>.md` ending with a **score by persona** and your weakest persona; the next drill leans toward it. Run one drill in Claude Code and one in Codex.

### Optional: `/sd-prototype`
≤90-minute synthetic-data proof for the chosen deep dive, producing one credible slide (`prototype/RESULT.md`).

---

## When a quota runs out (resuming)

Nothing finished is lost: every output is a file under the run directory, and every dispatched step writes a `<file>.done` marker **only** after it succeeded and its output validated.

1. Dispatch stops the affected worker with `[quota]` (exit 3). It does not retry or switch vendors; workers on the other vendor keep going.
2. See what is left:

   ```bash
   npm run sd -- pending
   ```

3. After the window resets, run the same skill again (`/sd-research` or `/sd-verify`). It runs only the pending items.
4. If you drive the pipeline from Claude Code and Claude itself runs out, the session stops mid-skill. Re-open it (or switch to Codex, where the same skills exist), check `pending`, and re-run the skill.

Details that keep resumes safe:
- An interrupted worker's half-written output has no `.done`, so stage validation fails until it is re-run; on re-run the leftover is moved to `raw/` instead of being mixed in.
- Quota is recognised from the CLI's own error status (Claude JSON `is_error`/HTTP 429, Codex error events), never from words in the model's answer.
- A verdict marker also records a hash of the checked claims. Verdicts from before this was added show as pending; if their claims have not changed, accept them with `npm run sd -- done verify/<track>.<vendor>.jsonl`.
- Fixed something by hand? Mark it finished with `npm run sd -- done tracks/<id>/claims.jsonl` (or `undone` to force a re-run).

---

## Suggested plan (fractions of the prep window)

| Share | Full mode (≥ 2 days) | Lite mode (≤ 24 h) |
|---|---|---|
| 0–10% | Read brief, write assessment, send clarification email · `/sd-intake` · `/sd-decompose` · gate | same, 3–4 tracks |
| 10–30% | `/sd-research` + Deep Research · `/sd-verify` · `/sd-merge` · pick slots · gate | `/sd-research` · `/sd-merge` · gate |
| 30–50% | `/sd-design` · `/sd-estimate` · accept ADRs · gate · `/sd-redteam` | same, skip prototype |
| 50–65% | `/sd-deck` · cut slides by hand | same |
| 65–100% | **Rehearse only:** `/sd-qa-drill` ×2, timed out-loud run-throughs, explain each slide without notes | same |

Check `/usage` in Claude Code (and Codex's usage status) before research, verify and design; avoid starting them with <25% of a 5-hour window left.

---

## Command reference

| Command | Purpose |
|---|---|
| `npm run sd -- init <name> [--lite] [--dir <folder>]` | Create a workspace (`workspaces/<name>/`, or `<folder>/<name>/`) and make it current |
| `npm run sd -- use <name\|path>` | Switch the current workspace (a name, or a path to an external one) |
| `npm run sd -- ls` / `wsdir` | List workspaces (repo folder and `SD_WORKSPACES_DIR`) / print the current one's absolute path |
| `npm run sd -- ws` / `dir` / `mode` | Print (and refresh `CONTEXT.md`) workspace paths / the run dir / full or lite |
| `npm run sd -- new <id>` | Create a run in the current workspace and set it current |
| `npm run sd -- approve <decompose\|merge\|design>` | Pass a human gate |
| `npm run sd -- import <track>` | Copy extracted Deep Research claims into the track's `claims.jsonl` (safe to repeat; needs a finished researcher run; used by `/sd-research`) |
| `npm run sd -- verdicts` | Verdict files that match the current claims (what `/sd-merge` reads) |
| `npm run sd -- pending` | Research tracks and verify checks that still need to run (no `.done` marker, or claims changed since the check) |
| `npm run sd -- done\|undone <path>` | Mark a step finished after a manual fix, or force a re-run |
| `npm run sd -- blind <track>` | Prepare blind verifier input (used by `/sd-verify`) |
| `npm run status` | Stage/gate table, pending work, claim verdicts, ADR status, dispatch calls, last quota hit per vendor, **time budget** |
| `npm run validate -- <stage\|all> [--track <id>]` | Check contract files (`intake`, `decompose`, `research`, `verify`, `merge`, `design`, `estimate`, `redteam`, `deck`, `qa`) |
| `npm run estimate` | Regenerate `design/estimates.md` from `calc_input` entries |
| `npm run deck` | Render diagrams + export PDF/PPTX |
| `bash scripts/dispatch.sh <claude\|codex> <role> <prompt-file> <out-file> [--web] [--files a,b] [--validate stage:track]` | Run one agent role in a fresh process; exit 0 ok · 3 quota · 4 CLI missing · 5 invalid output · 1 failed |
| `npm run review -- [scope] [--vendor codex\|agy]` | Review the harness itself in a fresh process (see below); `--help` lists scopes and options |
| `npm run sync` | (Re)link skills and agents into both tools (`-- --user` also links into `~/.codex/skills`) |
| `npm run smoke` | One call per CLI, checks ok + ledger |
| `npm test` | Offline end-to-end dry run on the fixture workspace `fixtures/workspace/` (no LLM calls) |
| `npm run export -- <dest>` | Copy the harness (no workspaces, no history) into a fresh git repo |
| `npm run typecheck` | TypeScript check of `scripts/` and `templates/` |

Use `SD_WORKSPACE=<path>` / `SD_RUN=<id>` to target another workspace or run, and `SD_WORKSPACES_DIR=<folder>` to keep new workspaces outside the repo.

---

## Reviewing the harness itself

Two skills review changes to the harness (not the research). Both run the role `agents/reviewer.md` in a fresh, read-only **Codex** process (default) or **Antigravity CLI** process (`--vendor agy`), and check the result against the `AGENTS.md` principles and this README.

| Skill | Reviews | When |
|---|---|---|
| `/sd-arch-review` | scripts, plus any contracts in the diff | before you commit a harness change |
| `/sd-spec-review` | skills, roles, templates, config, docs | after you add or edit one |

```bash
npm run review
```

```bash
npm run review -- skill sd-verify
```

Other scopes: `last`, `commit <ref>`, `range a..b`, `full`, `specs`, `recheck reviews/<file>.md`. Reviews go to `reviews/`; prompts and logs go to `reviews/raw/` (ignored). If code or contracts break a principle, the console shows a banner and macOS a notification; `--strict` turns that into exit code 6.

Workspaces are never in scope. Antigravity must not see a brief, so the script refuses `agy` while the repo holds a real workspace, has one in its git history, or has a `CONTEXT.md` that describes one. Use Codex then, or run `agy` in a copy made with `npm run export`. Antigravity is optional: install `agy` and sign in, or set `AGY_BIN`.

---

## Where things live

```text
skills/sd-*/SKILL.md     pipeline steps (single source; linked into .claude/skills and .agents/skills)
agents/*.md              agent roles (linked into .claude/agents/sd-<role>.md; prepended by dispatch.sh for Codex)
AGENTS.md / CLAUDE.md    shared rules for both tools
CONTEXT.md               generated: current workspace, run, brief and how to cite it (gitignored)
config/models.yaml       role → vendor/model/effort; CLI binary fallbacks
scripts/                 sd (CLI), dispatch, validate, estimate (engine), deck, presenter-guide, review (+ review-agy), sync, smoke, dry-run (+ regression), export-harness
templates/               workspace skeleton (workspace.yaml, .gitignore, estimate formulas), mandate, ADR, coverage, seed tracks, Marp theme
fixtures/workspace/      mini brief + canned run for the dry run
workspaces/<name>/       one research subject each (committed; raw/, verify/input/ and rendered deck files ignored); or <external folder>/<name>/
  runs/<id>/  intake/  tracks/<t>/{mandate.md,claims.jsonl(.done),notes.md,external/}  verify/{input/,<t>.<vendor>.jsonl(.done)}  merge/{pack/}
              design/{adr/,diagrams/,estimates.md,slot-selection.md}  redteam/  deck/  qa/  gates/  raw/  ledger.jsonl
```

---

## Troubleshooting

- **Validation fails:** read the listed errors; skills retry a worker once with the errors appended. Fix small things by hand and re-run `npm run validate -- <stage>`.
- **`[quota]` (exit 3):** the vendor's 5-hour window is used up. See "When a quota runs out" above.
- **`[invalid]` (exit 5):** the worker finished but its output failed validation; errors are in `raw/*.validate.txt`. Skills re-dispatch once with them appended.
- **`CLI not found` (exit 4):** set `CLAUDE_BIN` / `CODEX_BIN` (`AGY_BIN` for Antigravity reviews), or check `~/.local/bin`.
- **Deck number "not traceable":** add the value as a `calc_input` and re-run `npm run estimate`, or append `<!-- src: estimate:<name> | claim:<id> | brief:<line> -->` to the bullet.
- **Raw transcripts and the final message of every dispatch:** `<run>/raw/`; per-call log: `<run>/ledger.jsonl`.

## Rules worth remembering

- The brief and your notes go only to Claude Code and Codex (Antigravity may review the harness only); web searches use generic topic queries.
- Everything interviewer-facing traces to a brief line, an assumption id, a supported claim, or an estimate. Unanswered questions stay labeled as assumptions.
- Workspaces are committed with the policy above; keep this repo (and any external workspace folder) private while it holds a brief, and use `npm run export` to share the harness.
