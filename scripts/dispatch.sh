#!/usr/bin/env bash
# Run one agent role in a FRESH process on a given vendor.
# usage: dispatch.sh <claude|codex> <role|none> <prompt-file> <out-file> [--web] [--files a,b] [--model m] [--validate stage:track]
#
# Resumability contract:
#  - <out-file>.done is written ONLY after a successful call whose output passes --validate (if given).
#    Skills skip steps whose .done exists; a missing .done means "not finished", whatever files exist.
#  - For a verdict file the marker also holds claims=<hash of the blinded input>, so verdicts expire when claims change.
#  - Before running, a leftover <out-file> without .done (partial/interrupted) is moved to raw/ so it can't be mixed in.
#  - Quota is detected from the CLI's own error status (Claude JSON is_error/api_error_status, Codex error events),
#    never from model text. On quota: exit 3, no retry, no vendor swap. Transient error/timeout: one retry.
# Exit codes: 0 ok · 2 usage · 3 quota · 4 CLI missing · 5 output failed validation · 1 other error
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
TSX="$ROOT/node_modules/.bin/tsx"
VENDOR="${1:?vendor}"; ROLE="${2:?role}"; PROMPT_FILE="${3:?prompt-file}"; OUT="${4:?out-file}"; shift 4
WEB=0; FILES=""; MODEL_OVERRIDE=""; VALIDATE=""
while [ $# -gt 0 ]; do case "$1" in
  --web) WEB=1;; --files) FILES="$2"; shift;; --model) MODEL_OVERRIDE="$2"; shift;; --validate) VALIDATE="$2"; shift;;
  *) echo "unknown arg $1" >&2; exit 2;; esac; shift; done

RUNDIR="$("$TSX" scripts/sd.ts dir)" || { echo "no current workspace/run (npm run sd -- init <name>; npm run sd -- new <id>)" >&2; exit 2; }
export SD_RUN="$(basename "$RUNDIR")"
# The workspace may live outside the repo (sd init --dir / SD_WORKSPACES_DIR): grant workers write access there too.
WSDIR="$("$TSX" scripts/sd.ts wsdir)"; EXTRA_DIR=0
case "$WSDIR/" in "$ROOT"/*) ;; *) EXTRA_DIR=1;; esac
RAW="$RUNDIR/raw"; mkdir -p "$RAW" "$(dirname "$OUT")"
ROLE_FILE="agents/$ROLE.md"; [ "$ROLE" = none ] && ROLE_FILE=/dev/null; [ -e "$ROLE_FILE" ] || { echo "no role $ROLE_FILE" >&2; exit 2; }
[ -f "$PROMPT_FILE" ] || { echo "no prompt file $PROMPT_FILE" >&2; exit 2; }

IFS='|' read -r BIN_PATTERN MODEL EFFORT TIMEOUT < <("$TSX" scripts/sd.ts cfg "$VENDOR" "$ROLE")
[ -n "$MODEL_OVERRIDE" ] && MODEL="$MODEL_OVERRIDE"
resolve_bin() {
  local envvar; envvar="$(echo "$VENDOR" | tr a-z A-Z)_BIN"
  if [ -n "${!envvar:-}" ]; then echo "${!envvar}"; return; fi
  if command -v "$VENDOR" >/dev/null 2>&1; then command -v "$VENDOR"; return; fi
  if [ -x "$HOME/.local/bin/$VENDOR" ]; then echo "$HOME/.local/bin/$VENDOR"; return; fi
  local pat="${BIN_PATTERN/#\~/$HOME}"
  # shellcheck disable=SC2086
  ls -d $pat 2>/dev/null | sort -V | tail -1
}
BIN="$(IFS=; resolve_bin)"
[ -x "$BIN" ] || { echo "$VENDOR CLI not found (set $(echo "$VENDOR" | tr a-z A-Z)_BIN)" >&2; exit 4; }

STAMP="$(date +%Y%m%d-%H%M%S)-$ROLE-$VENDOR-$$"
# Hash what the verifier is about to read (same hash as claimsHash in lib.ts), before anything is moved or spent.
CLAIMS_HASH=""
case "$VALIDATE" in verify:*) IN="$RUNDIR/verify/input/$(basename "$OUT")"
  [ -s "$IN" ] || { echo "no blinded input $IN (npm run sd -- blind ${VALIDATE#*:})" >&2; exit 2; }
  CLAIMS_HASH="$(shasum -a 256 < "$IN" | cut -c1-16)"
  [[ "$CLAIMS_HASH" =~ ^[0-9a-f]{16}$ ]] || { echo "cannot hash $IN (is shasum installed?); nothing was run" >&2; exit 1; };; esac
# Not finished until proven otherwise; move any partial leftover aside.
rm -f "$OUT.done"
if [ -e "$OUT" ]; then mv "$OUT" "$RAW/$STAMP.prev.$(basename "$OUT")"; echo "moved unfinished $OUT -> $RAW/$STAMP.prev.$(basename "$OUT")" >&2; fi

FULL="$RAW/$STAMP.prompt.md"
{
  awk 'NR==1 && $0=="---" {fm=1; next} fm && $0=="---" {fm=0; next} !fm' "$ROLE_FILE"
  printf '\n\n'; "$TSX" scripts/sd.ts context
  printf 'Repo root is the working directory; relative paths below are relative to it (an external workspace is given as absolute paths).\n'
  printf 'The workspace description above is the context of this task: take the brief, run and citation paths from it wherever a role or AGENTS.md says CONTEXT.md. Do not open the CONTEXT.md file; it may describe another workspace.\n'
  if [ "$ROLE" = claim-extractor ]; then printf 'You are running on vendor: %s. producer_vendor is the vendor that wrote the report, not yours.\n' "$VENDOR"
  else printf 'You are running on vendor: %s. Use this value for producer_vendor / checker_vendor fields.\n' "$VENDOR"; fi
  if [ -n "$FILES" ]; then printf '\nFiles you may read (read nothing else except the brief, the assessment, AGENTS.md and templates/):\n'; tr ',' '\n' <<<"$FILES" | sed 's/^/- /'; fi
  [ "$WEB" = 1 ] && printf '\nWeb search is allowed. Use generic topic queries; never paste brief text into a search.\n'
  printf '\nExpected main output file: %s (write it in one go when your work is complete).\nWhen finished, reply with a 3-line summary of what you wrote.\n\n# Task\n' "$OUT"
  cat "$PROMPT_FILE"
} > "$FULL"

run_once() {  # $1 = raw base path
  local base="$1"
  if [ "$VENDOR" = claude ]; then
    local tools="Read,Grep,Glob,Write,Edit"; [ "$WEB" = 1 ] && tools="$tools,WebSearch,WebFetch"
    local allowed="Read Grep Glob WebSearch WebFetch Write(./workspaces/**) Edit(./workspaces/**)" extra=()
    [ "$EXTRA_DIR" = 1 ] && { allowed="$allowed Write(/$WSDIR/**) Edit(/$WSDIR/**)"; extra=(--add-dir "$WSDIR"); }
    perl -e 'alarm shift; exec @ARGV' "$TIMEOUT" "$BIN" -p --output-format json --no-session-persistence \
      ${MODEL:+--model "$MODEL"} ${EFFORT:+--effort "$EFFORT"} --tools "$tools" ${extra[@]+"${extra[@]}"} \
      --allowedTools "$allowed" \
      < "$FULL" > "$base.out" 2> "$base.err"
  else
    local args=(exec --json --skip-git-repo-check -s workspace-write --ephemeral -C "$ROOT" -o "$base.last.md")
    [ "$EXTRA_DIR" = 1 ] && args+=(--add-dir "$WSDIR")
    [ -n "$MODEL" ] && args+=(-m "$MODEL")
    [ -n "$EFFORT" ] && args+=(-c "model_reasoning_effort=\"$EFFORT\"")
    [ "$WEB" = 1 ] && args+=(-c 'web_search="live"')
    perl -e 'alarm shift; exec @ARGV' "$TIMEOUT" "$BIN" "${args[@]}" - < "$FULL" > "$base.out" 2> "$base.err"
  fi
}

STATUS=error; ATTEMPT=0
while [ $ATTEMPT -lt 2 ]; do
  ATTEMPT=$((ATTEMPT+1)); BASE="$RAW/$STAMP.a$ATTEMPT"; T0=$(date +%s)
  run_once "$BASE"; RC=$?
  STATUS="$("$TSX" scripts/sd.ts finish "$VENDOR" "$ROLE" "$BASE" "$OUT" "$MODEL" "$RC" "$(( ($(date +%s) - T0) * 1000 ))" "$ATTEMPT")"
  case "$STATUS" in ok|quota) break;; esac
  [ $ATTEMPT -lt 2 ] && { echo "attempt $ATTEMPT: $STATUS, retrying once…" >&2; sleep 5; }
done

if [ "$STATUS" = ok ]; then
  [ -e "$OUT" ] || { echo "worker reported success but $OUT was not written" >&2; exit 1; }
  if [ -n "$VALIDATE" ]; then
    WHO=()   # who wrote this output: fresh research must be this vendor's own claims, a verify job must be complete
    case "$ROLE:$VALIDATE" in researcher:research:*) WHO=(--producer "$VENDOR");; *:verify:*) WHO=(--checker "$VENDOR");; esac
    if ! "$TSX" scripts/validate.ts "${VALIDATE%%:*}" --track "${VALIDATE#*:}" ${WHO[@]+"${WHO[@]}"} > "$RAW/$STAMP.validate.txt" 2>&1; then
      cat "$RAW/$STAMP.validate.txt" >&2
      echo "[invalid] $ROLE@$VENDOR -> $OUT (no .done; errors in $RAW/$STAMP.validate.txt; retry with them appended)" >&2; exit 5
    fi
  fi
  # Publish the marker in one step, and only if every line of it was written.
  if { date -u +%FT%TZ && { [ -z "$CLAIMS_HASH" ] || echo "claims=$CLAIMS_HASH"; }; } > "$OUT.done.tmp" && mv -f "$OUT.done.tmp" "$OUT.done"; then :
  else rm -f "$OUT.done.tmp" "$OUT.done"; echo "cannot write $OUT.done" >&2; exit 1; fi
  echo "[ok] $ROLE@$VENDOR -> $OUT (done)"; exit 0
fi
case "$STATUS" in
  quota) echo "[quota] $VENDOR window exhausted. Stage paused; finished steps keep their .done markers. Re-run the same skill after the reset — it resumes from 'npm run sd -- pending'. Do NOT swap vendor for verifiers." >&2; exit 3;;
  *) echo "[$STATUS] $ROLE@$VENDOR failed twice; see $RAW/$STAMP.a*.{out,err}" >&2; exit 1;;
esac
