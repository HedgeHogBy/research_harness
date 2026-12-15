#!/usr/bin/env bash
# Review of the harness itself (scripts, skills, roles, docs) in a FRESH console process.
# Role: agents/reviewer.md. Vendor, models, effort: config/models.yaml. Used by /sd-arch-review and /sd-spec-review.
#
# usage: scripts/review.sh [scope] [options]        (npm run review -- [scope] [options])
# scope:
#   (default)          working tree + current branch vs the base branch; on the base branch: uncommitted changes only
#                      (in a repo without commits: every file that git does not ignore)
#   last               the last commit (HEAD)
#   commit <ref>       one commit
#   range <a>..<b>     a commit range
#   full               whole harness: code and architecture audit against AGENTS.md, README.md and the contracts
#   specs              all contracts: skills/, agents/, templates/, config/ and the docs, against AGENTS.md and the scripts
#   skill <name>       one skill (skills/<name>) with the roles, scripts and templates it uses
#   recheck <review>   cheap follow-up of an earlier review (reviews/<stamp>-<scope>.md): checks only its H/M findings
#                      against the changes since that review, plus new problems in those changes.
#                      Baseline: reviewed-commit= in <review>.done, or --base <ref>. It is never guessed.
# options:
#   --vendor <v>       runner CLI: codex or agy (default from config/models.yaml, or $REVIEW_VENDOR)
#   --base <ref>       default scope: base branch (default: main, else master); recheck: baseline commit
#   --focus "<text>"   extra focus for this run (e.g. "quota handling in dispatch.sh")
#   --model <m>        override the model
#   --effort <e>       override reasoning effort (low|medium|high|xhigh)
#   --web              allow web search / web reads (generic queries only)
#   --out <file>       output file (default: reviews/<stamp>-<scope>.md)
#   --dry-run          print the prompt and the command, run nothing
#   --strict           exit 6 when code or contracts deviate from AGENTS.md (for hooks/CI)
#   --no-notify        no macOS notification (the console banner still shows)
#
# Spec scopes (specs, skill) use <vendor>_model_spec and <vendor>_effort; code scopes use <vendor>_model and
# <vendor>_effort_code. A recheck uses the settings of the review it checks.
# Confidentiality (AGENTS.md principle 9): workspaces are never in scope. Antigravity (agy) must not see brief content,
# so agy is refused while this repo holds a real workspace, its git history or a CONTEXT.md that describes one.
# The reviewer runs in a read-only sandbox. Progress streams to this console; prompt and log go to reviews/raw/.
# <out>.done is written only after a successful run. It holds the UTC end time and reviewed-commit=<full HEAD SHA>.
# Binary overrides: $CODEX_BIN, $AGY_BIN.
# Exit codes: 0 ok · 2 usage/refused · 3 quota · 4 CLI missing · 6 deviations (--strict only) · 1 other error
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
ROLE=reviewer; ROLE_FILE="agents/$ROLE.md"; CFG="config/models.yaml"

die() { echo "review: $*" >&2; exit 2; }
SCOPE=default; REF=""; VENDOR="${REVIEW_VENDOR:-}"; BASE=""; FOCUS=""; MODEL=""; EFFORT=""; WEB=0; OUT=""; DRY=0; STRICT=0; NOTIFY=1
while [ $# -gt 0 ]; do case "$1" in
  last|full|specs) SCOPE="$1";;
  commit) SCOPE=commit; REF="${2:?commit needs a ref}"; shift;;
  range)  SCOPE=range;  REF="${2:?range needs a..b}"; shift;;
  skill)  SCOPE=skill;  REF="${2:?skill needs a name (ls skills)}"; shift;;
  recheck) SCOPE=recheck; REF="${2:?recheck needs a review file (ls reviews)}"; shift;;
  --strict) STRICT=1;; --no-notify) NOTIFY=0;;
  --vendor) VENDOR="${2:?}"; shift;;
  --base) BASE="${2:?}"; shift;; --focus) FOCUS="${2:?}"; shift;;
  --model) MODEL="${2:?}"; shift;; --effort) EFFORT="${2:?}"; shift;;
  --out) OUT="${2:?}"; shift;; --web) WEB=1;; --dry-run) DRY=1;;
  -h|--help) sed -n '2,/^set -/p' "$0" | sed '$d'; exit 0;;
  *) die "unknown arg $1 (see --help)";; esac; shift; done

# Parse the review's last-line marker; alert when code or contracts deviate from AGENTS.md.
# Returns 1 if there are code/spec deviations, 0 otherwise.
alert_deviations() {
  local f="$1" line code spec doc high
  line="$(grep -E '^CONTRACT_DEVIATIONS:' "$f" | tail -1)"
  if [ -z "$line" ]; then
    echo "[warn] no CONTRACT_DEVIATIONS line in the review; read its 'Rule traceability' section by hand." >&2; return 0
  fi
  code="$(sed -nE 's/.*code=([0-9]+).*/\1/p' <<<"$line")"; spec="$(sed -nE 's/.*spec=([0-9]+).*/\1/p' <<<"$line")"
  doc="$(sed -nE 's/.*doc=([0-9]+).*/\1/p' <<<"$line")"; high="$(sed -nE 's/.*high=([0-9]+).*/\1/p' <<<"$line")"
  code=${code:-0}; spec=${spec:-0}; doc=${doc:-0}; high=${high:-0}
  echo "  deviations from AGENTS.md: code=$code spec=$spec doc=$doc (high: $high)"
  [ $((code + spec)) -gt 0 ] || return 0
  local red=$'\033[1;31m' off=$'\033[0m'; [ -t 1 ] || { red=""; off=""; }
  printf '\a\n%s━━━ ⚠  HARNESS DEVIATES FROM AGENTS.md: code=%s spec=%s (high: %s) ━━━%s\n' "$red" "$code" "$spec" "$high" "$off"
  awk '/^## ⚠ Deviations from AGENTS.md/{p=1; next} p && /^## /{exit} p' "$f" | sed '/^[[:space:]]*$/d'
  printf '%s━━━ full review: %s ━━━%s\n' "$red" "$f" "$off"
  if [ "$NOTIFY" = 1 ] && command -v osascript >/dev/null 2>&1; then
    osascript -e "display notification \"code=$code spec=$spec (high: $high) — see $(basename "$f")\" with title \"Review: deviates from AGENTS.md\" sound name \"Basso\"" >/dev/null 2>&1 || true
  fi
  return 1
}
if [ -n "${REVIEW_ALERT_ONLY:-}" ]; then alert_deviations "$REVIEW_ALERT_ONLY"; exit $?; fi   # test hook


# --- config: role line + binary pattern from config/models.yaml
cfg() { awk -v k="$1" -v r="$ROLE" '$1==r":" { if (match($0, k": *[^,}]+")) { v=substr($0,RSTART,RLENGTH); sub(k": *","",v); gsub(/[ "]/,"",v); print v } }' "$CFG"; }
[ -f "$CFG" ] && [ -f "$ROLE_FILE" ] || die "missing $CFG or $ROLE_FILE"
[ -n "$VENDOR" ] || VENDOR="$(cfg vendor)"
VENDOR="${VENDOR:-codex}"
case "$VENDOR" in codex|agy) ;; *) die "unknown vendor '$VENDOR' (use: codex or agy)";; esac
# Kind of review: spec (specs, skill) or code (all others). A recheck takes the kind of the
# review it checks, from that review's file name (<stamp>-<label>.md).
KIND=code
case "$SCOPE" in
  specs|skill) KIND=spec;;
  recheck) [ -f "$REF" ] || die "no review file $REF (ls reviews)"
           case "$(basename "$REF" .md | cut -d- -f3- | sed "s/^recheck-//")" in skill-*|specs) KIND=spec;; esac;;
esac
EFFORT_ARG="$EFFORT"
if [ "$KIND" = spec ]; then
  [ -n "$MODEL" ]  || MODEL="$(cfg "${VENDOR}_model_spec")"
  [ -n "$EFFORT" ] || EFFORT="$(cfg "${VENDOR}_effort")"
else
  [ -n "$EFFORT" ] || EFFORT="$(cfg "${VENDOR}_effort_code")"
fi
[ -n "$MODEL" ]  || MODEL="$(cfg "${VENDOR}_model")"
[ -n "$EFFORT" ] || EFFORT="$(cfg "${VENDOR}_effort")"
if [ "$VENDOR" = agy ] && [ -z "$EFFORT_ARG" ]; then
  case "$MODEL" in *-low|*-medium|*-high|*-xhigh|*-max) EFFORT="";; esac
fi
TIMEOUT="$(cfg timeout_s)"; TIMEOUT="${TIMEOUT:-1800}"
BIN_PATTERN="$(awk -v v="$VENDOR" '/^binaries:/{b=1;next} b && /^[^[:space:]]/{b=0} b && $1==v":" {sub(/^[^:]*: */,""); gsub(/"/,""); print; exit}' "$CFG")"
resolve_bin() {
  local pat="${BIN_PATTERN/#\~/$HOME}"
  if [ "$VENDOR" = codex ]; then
    if [ -n "${CODEX_BIN:-}" ]; then echo "$CODEX_BIN"; return; fi
    if command -v codex >/dev/null 2>&1; then command -v codex; return; fi
    if [ -x "$HOME/.local/bin/codex" ]; then echo "$HOME/.local/bin/codex"; return; fi
  else
    if [ -n "${AGY_BIN:-}" ]; then echo "$AGY_BIN"; return; fi
    if command -v agy >/dev/null 2>&1; then command -v agy; return; fi
    if [ -x "$HOME/.gemini/bin/agy" ]; then echo "$HOME/.gemini/bin/agy"; return; fi
    if [ -x "$HOME/.local/bin/agy" ]; then echo "$HOME/.local/bin/agy"; return; fi
  fi
  if [ -n "$pat" ]; then
    # shellcheck disable=SC2086
    ls -d $pat 2>/dev/null | sort -V | tail -1
  fi
}
BIN="$(resolve_bin)"
if [ "$DRY" = 0 ] && [ ! -x "$BIN" ]; then
  if [ "$VENDOR" = codex ]; then
    echo "review: codex CLI not found (set CODEX_BIN)" >&2; exit 4
  else
    echo "review: agy CLI not found (set AGY_BIN)" >&2; exit 4
  fi
fi
if [ "$DRY" = 0 ] && [ "$VENDOR" = agy ] && ! command -v node >/dev/null 2>&1; then
  echo "review: node is required to run agy reviews" >&2; exit 4
fi

# --- scope -> what the reviewer must look at
git rev-parse --git-dir >/dev/null 2>&1 || die "not a git repo"
BRANCH="$(git branch --show-current)"
if HEAD_FULL="$(git rev-parse -q --verify HEAD)"; then HEAD_SHA="$(git rev-parse --short HEAD)"; else HEAD_FULL=""; HEAD_SHA="none (no commits yet)"; fi
case "$SCOPE" in last|commit|range|recheck) [ -n "$HEAD_FULL" ] || die "'$SCOPE' needs a commit, and this repo has none yet. Use: (default) | full | specs | skill <name>";; esac

# Never in scope: workspace content (briefs, runs) and earlier reviews.
WS_GLOB=':(glob)workspaces/*/**'
PATHS=(. ':(exclude,glob)workspaces/*/**' ':(exclude)CONTEXT.md' ':(exclude)reviews')
PATHS_SHOWN="-- . ':(exclude,glob)workspaces/*/**' ':(exclude)CONTEXT.md' ':(exclude)reviews'"
if [ "$VENDOR" = agy ]; then
  WHY=""
  for d in workspaces/*/; do case "$d" in 'workspaces/*/'|workspaces/_*) ;; *) WHY="$d exists";; esac; done
  [ -f CONTEXT.md ] && ! grep -q '^- Workspace: `workspaces/_' CONTEXT.md && WHY="CONTEXT.md describes a real workspace"
  [ -n "$HEAD_FULL" ] && [ -n "$(git log --all -1 --format=%h -- "$WS_GLOB")" ] && WHY="git history contains workspace files"
  [ -z "$WHY" ] || die "refusing agy: $WHY, and brief content may go only to Claude Code and Codex (AGENTS.md principle 9). Use --vendor codex, or run agy in a clean copy (npm run export -- <dest>)"
fi
BASE_ARG="$BASE"
if [ -z "$BASE" ]; then
  for b in main master; do git show-ref -q --verify "refs/heads/$b" && { BASE="$b"; break; }; done
fi
UNTRACKED="$(git ls-files --others --exclude-standard -- "${PATHS[@]}")"
DIFF=()   # the git command that shows the change; empty = no diff, read the files
case "$SCOPE" in
  default)
    if [ -z "$HEAD_FULL" ]; then
      UNTRACKED="$(git ls-files --cached --others --exclude-standard -- "${PATHS[@]}")"
      DESC="every harness file in the working tree; the repo has no commits yet, so all files are new"
    elif [ -n "$BASE" ] && [ "$BRANCH" != "$BASE" ]; then
      MB="$(git merge-base "$BASE" HEAD)" || die "no common ancestor with '$BASE'; pass --base <ref>"
      DIFF=(git diff "$MB")
      DESC="all changes on branch '$BRANCH' since it left '$BASE' (merge-base ${MB:0:7}), committed and uncommitted"
    else
      DIFF=(git diff HEAD); DESC="uncommitted changes on '$BRANCH' (staged and unstaged)"
      if [ -z "$(git diff HEAD --name-only -- "${PATHS[@]}")" ] && [ -z "$UNTRACKED" ]; then
        die "nothing to review: no uncommitted harness changes on '$BRANCH'. Try: last | commit <ref> | range a..b | full | specs"
      fi
    fi
    LABEL="$(printf %s "${BRANCH:-detached}" | tr -c 'A-Za-z0-9.-' '_')";;
  last)   DIFF=(git show HEAD); DESC="the last commit $HEAD_SHA: $(git log -1 --format=%s)"; LABEL="last-$HEAD_SHA"; UNTRACKED="";;
  commit) git rev-parse -q --verify "$REF^{commit}" >/dev/null || die "unknown commit $REF"
          DIFF=(git show "$REF"); DESC="commit $REF: $(git log -1 --format=%s "$REF")"; LABEL="commit-$(git rev-parse --short "$REF")"; UNTRACKED="";;
  range)  [[ "$REF" == *..* ]] || die "range must be a..b"
          git rev-parse -q "$REF" -- >/dev/null 2>&1 || die "unknown range $REF"
          DIFF=(git diff "$REF"); DESC="commit range $REF (see also: git log --oneline $REF)"; LABEL="range-$(printf %s "$REF" | tr -c 'A-Za-z0-9.-' '_')"; UNTRACKED="";;
  full)   DESC="the whole harness (list: git ls-files --cached --others --exclude-standard $PATHS_SHOWN): code and architecture audit, including uncommitted edits"; LABEL="full"; UNTRACKED="";;
  specs)  DESC="the contracts only: AGENTS.md, CLAUDE.md, README.md, workspaces/README.md, skills/, agents/, templates/ and config/models.yaml, including uncommitted edits. Trace them against the AGENTS.md principles, check them against each other, and check every command, path, flag, field and file format they name against scripts/ (read scripts only as evidence of the actual behaviour)"; LABEL="specs"; UNTRACKED="";;
  skill)  [ -f "skills/$REF/SKILL.md" ] || die "no skill skills/$REF (have: $(ls skills | tr '\n' ' '))"
          DESC="one skill contract: skills/$REF/SKILL.md, with the roles in agents/, the templates and the scripts it names, including uncommitted edits. Trace it against the AGENTS.md principles, check its inputs and outputs against the skills before and after it in the pipeline, and check every command and file format it names against scripts/"; LABEL="skill-$REF"; UNTRACKED="";;
  recheck)
    PREV_LABEL="$(basename "$REF" .md | cut -d- -f3-)"
    # The exact HEAD of the earlier run. Never guess it from the file's timestamp: the stamp has no time zone.
    if [ -n "$BASE_ARG" ]; then PREV_SHA="$BASE_ARG"; PREV_FROM="--base"
    else
      PREV_SHA="$(sed -nE 's/^reviewed-commit=([0-9a-f]+)$/\1/p' "$REF.done" 2>/dev/null | tail -1)"; PREV_FROM="$REF.done"
      [ -n "$PREV_SHA" ] || die "no reviewed commit recorded for $REF (no reviewed-commit= in $REF.done; the repo may have had no commits then). Give the commit that review saw: recheck $REF --base <ref>"
    fi
    git rev-parse -q --verify "$PREV_SHA^{commit}" >/dev/null || die "baseline $PREV_SHA (from $PREV_FROM) is not a commit in this repo. Give the commit that review saw: recheck $REF --base <ref>"
    PREV_SHA="$(git rev-parse --short "$PREV_SHA^{commit}")"
    echo "review: recheck baseline $PREV_SHA (from $PREV_FROM)" >&2
    DIFF=(git diff "$PREV_SHA")
    DESC="a recheck of the earlier review $REF (made at $PREV_SHA). The fixes are the changes since then: committed, uncommitted and new untracked files"
    LABEL="recheck-$PREV_LABEL";;
esac

STAMP="$(date +%Y%m%d-%H%M%S)"
mkdir -p reviews/raw
OUT="${OUT:-reviews/$STAMP-$LABEL.md}"; mkdir -p "$(dirname "$OUT")"
PROMPT="reviews/raw/$STAMP-$LABEL.prompt.md"; LOG="reviews/raw/$STAMP-$LABEL.log"

{
  if [ "$SCOPE" = recheck ]; then
    # Only the role, the sources of truth and the evidence rule: the full checklist and output format do not apply.
    awk 'NR==1 && $0=="---" {fm=1; next} fm && $0=="---" {fm=0; next} fm {next}
         /^\*\*Review at least:\*\*/ {skip=1} /^\*\*Evidence rule:\*\*/ {skip=0; print; next}
         /^\*\*Output\*\*/ {skip=1} !skip' "$ROLE_FILE"
  else
    awk 'NR==1 && $0=="---" {fm=1; next} fm && $0=="---" {fm=0; next} !fm' "$ROLE_FILE"
  fi
  printf '\n\n# Context\n'
  printf -- '- Repo root is the working directory. Date: %s. Branch: %s. HEAD: %s.\n' "$(date +%F)" "${BRANCH:-detached}" "$HEAD_SHA"
  printf -- '- You run on vendor %s, model %s, in a read-only sandbox.\n' "$VENDOR" "$MODEL"
  printf -- '- Project rules, if present: AGENTS.md, CLAUDE.md.\n'
  if [ "$SCOPE" = recheck ]; then
    printf -- '- Do not read README.md in full. Open only the sections that a finding cites.\n'
  else
    printf -- '- Always read AGENTS.md, README.md and config/models.yaml in full: the "Rule traceability" section is required in every review, whatever the scope.\n'
  fi
  printf -- '- Out of bounds: do not open CONTEXT.md or anything under workspaces/<name>/, and do not let a recursive search or git command read them. They hold confidential briefs. Use fixtures/workspace/ when you need an example run.\n'
  [ "$WEB" = 1 ] && printf -- '- Web search is allowed. Use generic topic queries; never paste project code or text into a search.\n'
  printf '\n# Scope\nReview %s.\n' "$DESC"
  if [ ${#DIFF[@]} -gt 0 ]; then
    printf '\nGet the change with `%s` (replace the `.` with a path to narrow it). Read surrounding code and the relevant contracts before judging a hunk; review the change in context, and report pre-existing problems only if the change makes them worse (tag them `pre-existing`).\n\nChanged files:\n```\n' "${DIFF[*]} $PATHS_SHOWN"
    "${DIFF[@]}" --stat=200 -- "${PATHS[@]}" 2>/dev/null | tail -n 80
    printf '```\n'
  fi
  if [ -n "$UNTRACKED" ]; then printf '\nNew untracked files (part of the change; read them directly):\n```\n%s\n```\n' "$UNTRACKED"; fi
  # Static checks run here, because the reviewer's sandbox is read-only.
  if [ "$KIND" = code ] && [ -x node_modules/.bin/tsc ]; then
    printf '\n# `tsc --noEmit` and `bash -n scripts/*.sh` output (empty = clean)\n```\n'
    { perl -e 'alarm 120; exec @ARGV' node_modules/.bin/tsc --noEmit; for f in scripts/*.sh; do bash -n "$f"; done; } 2>&1 | tail -n 60
    printf '```\n'
  fi
  if [ "$SCOPE" = recheck ]; then
    cat <<RECHECK

# Recheck task
1. Read the earlier review $REF. Take every H and M finding: the findings table, the "Deviations from AGENTS.md" bullets and the H/M rows of the traceability and contract tables. Skip L findings.
2. For each finding, read only the files and lines it cites and the parts of the diff that touch them. Decide its status: **fixed**, **partly fixed**, **open** or **disputed** (the fix changed the requirement instead of the artifact, or the finding was wrong). Give evidence (path:line, quote of 3 lines or less).
3. Read the rest of the diff once. Report only H or M problems that the fixes introduced. Do not start a new full review, and do not report problems that the diff does not touch.

# Output (overrides any other format)
1. \`# Recheck: $PREV_LABEL\` and a 2-line verdict: **ship / ship with fixes / block**. Block if an H finding is open or partly fixed, or a fix added an H problem.
2. \`## ⚠ Deviations from AGENTS.md\` (only if a code or spec deviation of the earlier review is still open or partly fixed, or a fix added one), directly after the verdict: one bullet each, \`[H/M] code|spec · what AGENTS.md requires (principle or line) · what the artifact does now (path:line) · fix\`.
3. \`## Findings\`: a table \`# (as in the earlier review) · severity · finding (one line) · status · evidence\`.
4. \`## New problems\`: a table \`# · severity (H/M) · finding · evidence · fix\`, or "None".
5. The last line, exactly: \`CONTRACT_DEVIATIONS: code=<n> spec=<n> doc=<n> high=<n>\`. Count only the deviations that are still open or partly fixed, plus new ones.
RECHECK
  fi
  [ -n "$FOCUS" ] && printf '\n# Extra focus for this run\n%s\n' "$FOCUS"
  printf '\n# Output\nDo not write any files. Your final message is the complete review in the format above; it is saved to %s.\n' "$OUT"
} > "$PROMPT"

if [ "$VENDOR" = codex ]; then
  ARGS=(exec --skip-git-repo-check -s read-only --ephemeral -C "$ROOT" -o "$OUT")
  [ -n "$MODEL" ]  && ARGS+=(-m "$MODEL")
  [ -n "$EFFORT" ] && ARGS+=(-c "model_reasoning_effort=\"$EFFORT\"")
  [ "$WEB" = 1 ]   && ARGS+=(-c 'web_search="live"')

  if [ "$DRY" = 1 ]; then
    cat "$PROMPT"; echo; echo "---"; echo "command: ${BIN:-codex} ${ARGS[*]} - < $PROMPT   (timeout ${TIMEOUT}s)"; exit 0
  fi

  echo "▶ reviewer @ codex/$MODEL (effort ${EFFORT:-from-model}, timeout ${TIMEOUT}s)"
  echo "  scope:  $DESC"
  echo "  output: $OUT   log: $LOG"
  rm -f "$OUT.done"
  T0=$(date +%s)
  perl -e 'alarm shift; exec @ARGV' "$TIMEOUT" "$BIN" "${ARGS[@]}" - < "$PROMPT" 2>&1 | tee "$LOG"
  RC=${PIPESTATUS[0]}
  SECS=$(( $(date +%s) - T0 ))
else
  WEB_ALLOW=""; WEB_DENY=',"read_url(*)"'
  if [ "$WEB" = 1 ]; then
    WEB_ALLOW='"read_url(*)"'
    WEB_DENY=""
  fi
  AGY_SETTINGS='{"agentMode":"","toolPermission":"proceed-in-sandbox","enableTerminalSandbox":true,"permissions":{"allow":['"$WEB_ALLOW"'],"deny":["write_file(*)","edit_file(*)","mcp(*)","execute_url(*)"'"$WEB_DENY"',"command(rm)","command(mv)","command(cp)","command(chmod)","command(chown)","command(mkdir)","command(rmdir)","command(touch)","command(tee)","command(git commit)","command(git push)","command(git checkout)","command(git switch)","command(git reset)","command(git clean)","command(git restore)","command(git add)","command(git apply)","command(git merge)","command(git rebase)","command(npm install)","command(npm ci)","command(sudo)"]}}'
  ARGS=(--input-format stream-json --output-format stream-json --disable-slash-commands --sandbox --settings "$AGY_SETTINGS")
  [ -n "$MODEL" ]  && ARGS+=(--model "$MODEL")
  [ -n "$EFFORT" ] && ARGS+=(--effort "$EFFORT")

  if [ "$DRY" = 1 ]; then
    cat "$PROMPT"; echo; echo "---"; echo "command: ${BIN:-agy} ${ARGS[*]}   (stream-json prompt from $PROMPT, timeout ${TIMEOUT}s)"; exit 0
  fi

  echo "▶ reviewer @ agy/$MODEL (effort ${EFFORT:-from-model}, timeout ${TIMEOUT}s)"
  echo "  scope:  $DESC"
  echo "  output: $OUT   log: $LOG"
  rm -f "$OUT.done"
  T0=$(date +%s)
  node "$ROOT/scripts/review-agy.mjs" --bin "$BIN" --prompt "$PROMPT" --out "$OUT" --log "$LOG" --timeout "$TIMEOUT" -- "${ARGS[@]}"
  RC=$?
  SECS=$(( $(date +%s) - T0 ))
fi

if [ "$RC" = 0 ] && [ -s "$OUT" ]; then
  { date -u +%FT%TZ; echo "reviewed-commit=$HEAD_FULL"; } > "$OUT.done"
  echo; echo "[ok] review written to $OUT (${SECS}s)"
  alert_deviations "$OUT"; DEV=$?
  [ "$DEV" = 1 ] && [ "$STRICT" = 1 ] && exit 6
  exit 0
fi
# Quota: only the CLI's own error lines count. The log also holds file contents, and this harness talks about quotas a lot.
if [ "$VENDOR" = codex ]; then ERRS="$(grep -E '^(ERROR|Error|error)' "$LOG" | tail -5)"
else ERRS="$(grep -v '"event":"step_update"' "$LOG" | tail -20)"; fi
if grep -qiE 'usage limit|rate.?limit|quota|resource_exhausted|too many requests|\b429\b' <<<"$ERRS"; then
  echo "[quota] $VENDOR usage window exhausted; re-run after the reset. Log: $LOG" >&2; exit 3
fi
[ "$RC" = 142 ] && echo "[timeout] after ${TIMEOUT}s; narrow the scope or raise timeout_s in $CFG" >&2
echo "[error] reviewer failed (rc=$RC, ${SECS}s); see $LOG" >&2; exit 1
