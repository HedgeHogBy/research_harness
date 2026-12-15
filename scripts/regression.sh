#!/usr/bin/env bash
# Regression checks on disposable copies of the fixture run (no LLM calls; dispatch runs against a stub CLI).
# Works in its own temporary workspace outside the repo, with a space in its path, and deletes only that.
# Called by scripts/dry-run.sh. usage: regression.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
TSX=node_modules/.bin/tsx; T=t1-ingest
TMPROOT="${TMPDIR:-/tmp}"; TMP="$(mktemp -d "${TMPROOT%/}/sd regression.XXXXXX")"; trap 'rm -rf "$TMP"' EXIT
export SD_WORKSPACE="$TMP/ws" SD_RUN=regression; R="$SD_WORKSPACE/runs/$SD_RUN"; BRIEF_FILE="$SD_WORKSPACE/brief.md"
CLAIMS="$R/tracks/$T/claims.jsonl"; E="$R/tracks/$T/claims.external.jsonl"; OUT="$R/verify/$T.codex.jsonl"
CONTEXT_BEFORE="$(cat CONTEXT.md 2>/dev/null || echo none)"
reset() { rm -rf "$TMP/ws"; mkdir -p "$SD_WORKSPACE/runs"; cp fixtures/workspace/workspace.yaml fixtures/workspace/brief.md "$SD_WORKSPACE/"
  cp -R fixtures/workspace/run "$R"; mkdir -p "$R/raw"; "$TSX" scripts/estimate.ts >/dev/null; }
change_claim() { perl -pi -e 's/"claim":"GBFS[^"]*"/"claim":"A different claim."/' "$CLAIMS"; }
# extracted <id>: an extraction that finished, holding one claim with that id
extracted() { head -1 "fixtures/workspace/run/tracks/$T/claims.jsonl" | sed -e "s/$T-c001/$1/" -e 's/"producer_vendor":"claude"/"producer_vendor":"claude-dr"/' > "$E"; echo fixture > "$E.done"; }
fail() { echo "REGRESSION FAILED: $*" >&2; exit 1; }
passes() { "$TSX" scripts/validate.ts "$@" >/dev/null 2>&1 || fail "validate $* should pass ($WHAT)"; }
rejects() { local want="$1"; shift; local out; if out="$("$TSX" scripts/validate.ts "$@" 2>&1)"; then fail "validate $* should fail ($WHAT)"; fi
  grep -qF -- "$want" <<<"$out" || fail "validate $*: no '$want' ($WHAT)"; }
pending() { "$TSX" scripts/sd.ts pending | grep '^verify pending'; }

WHAT="verdicts expire when the claim text changes under the same id"
reset; passes verify
perl -pi -e 's/"claim":"GBFS[^"]*"/"claim":"A different claim."/' "$R/tracks/$T/claims.jsonl"
rejects "verify/$T.codex.jsonl: not done, or the claims changed" verify
grep -q "$T.codex" <<<"$(pending)" || fail "$WHAT: not pending"
! grep -q "$T.claude" <<<"$(pending)" || fail "$WHAT: the untouched checker is pending too"

rejects "claim:$T-c001 is unknown or has no current supporting verdict" deck

WHAT="dispatch stamps the verdict marker so the re-check counts"
"$TSX" scripts/sd.ts blind "$T" >/dev/null
cp "$OUT" "$TMP/verdicts"; echo verify > "$R/raw/p.md"
printf '#!/usr/bin/env bash\ncat >/dev/null\ntouch "%s"\ncp "%s" "%s"\n' "$TMP/called" "$TMP/verdicts" "$OUT" > "$TMP/codex"; chmod +x "$TMP/codex"
verify_job() { CODEX_BIN="$TMP/codex" bash scripts/dispatch.sh codex verifier "$R/raw/p.md" "$OUT" --files "$R/verify/input/$T.codex.jsonl" --validate "verify:$T" >/dev/null 2>&1; }
verify_job || fail "$WHAT: dispatch failed"
passes verify; passes deck
grep -q 'verify pending:   none' <<<"$(pending)" || fail "$WHAT: still pending"

WHAT="dispatch runs nothing and moves nothing when it cannot hash the claims"
mkdir -p "$TMP/bin"; printf '#!/usr/bin/env bash\nexit 1\n' > "$TMP/bin/shasum"; chmod +x "$TMP/bin/shasum"; rm -f "$TMP/called"
if PATH="$TMP/bin:$PATH" verify_job; then fail "$WHAT: exit 0"; fi
[ ! -e "$TMP/called" ] || fail "$WHAT: the CLI was called"
[ -s "$OUT" ] && [ -s "$OUT.done" ] || fail "$WHAT: earlier verdicts are gone"

WHAT="dispatch writes no marker, and does not report success, when the marker cannot be completed"
printf '#!/usr/bin/env bash\n[ "$1" != -u ] || exit 1\nexec /bin/date "$@"\n' > "$TMP/bin/date"; chmod +x "$TMP/bin/date"; rm "$TMP/bin/shasum"
if PATH="$TMP/bin:$PATH" verify_job; then fail "$WHAT: exit 0"; fi
[ -e "$TMP/called" ] || fail "$WHAT: the stub CLI did not run"
[ ! -e "$OUT.done" ] && [ ! -e "$OUT.done.tmp" ] || fail "$WHAT: a marker exists"

WHAT="the worker prompt names the selected workspace and not the checkout's CONTEXT.md"
P="$(ls -t "$R"/raw/*verifier*.prompt.md | head -1)"
grep -qF "$SD_WORKSPACE/brief.md" "$P" && grep -q 'Do not open the CONTEXT.md file' "$P" || fail "$WHAT"

WHAT="dispatch leaves the active workspace's CONTEXT.md alone"
[ "$(cat CONTEXT.md 2>/dev/null || echo none)" = "$CONTEXT_BEFORE" ] || fail "$WHAT"

WHAT="the merger is not given verdicts from a checker that has no claims left"
reset; [ "$("$TSX" scripts/sd.ts verdicts | wc -l | tr -d ' ')" = 2 ] || fail "$WHAT: baseline"
perl -ni -e 'print unless /-c002"/' "$CLAIMS"
[ "$("$TSX" scripts/sd.ts verdicts)" = "verify/$T.codex.jsonl" ] || fail "$WHAT"

WHAT="imported claims survive a researcher re-run and need a check"
reset; extracted "$T-x001"
rejects "1 imported claims are not in claims.jsonl" research
"$TSX" scripts/sd.ts import "$T" >/dev/null; "$TSX" scripts/sd.ts import "$T" >/dev/null
[ "$(grep -c . "$CLAIMS")" = 3 ] || fail "$WHAT: import is not repeatable"
passes research
grep -q "$T.codex" <<<"$(pending)" || fail "$WHAT: not pending"

WHAT="an import never stands in for research that did not finish"
reset; extracted "$T-x001"; rm "$CLAIMS" "$CLAIMS.done"
! "$TSX" scripts/sd.ts import "$T" >/dev/null 2>&1 || fail "$WHAT: imported"
[ ! -e "$CLAIMS" ] || fail "$WHAT: claims.jsonl was created"

WHAT="an import never replaces the researcher's own claims"
reset; extracted "$T-c001"; cp "$CLAIMS" "$TMP/before"
! "$TSX" scripts/sd.ts import "$T" >/dev/null 2>&1 || fail "$WHAT: imported"
cmp -s "$CLAIMS" "$TMP/before" || fail "$WHAT: claims.jsonl changed"

WHAT="a researcher claim with an import id is rejected, never dropped"
reset; extracted "$T-x001"; sed -i.bak "s/$T-c001/$T-x007/" "$CLAIMS"; rm "$CLAIMS.bak"; cp "$CLAIMS" "$TMP/before"
rejects "-x ids are reserved for imported reports" research --track "$T"
! "$TSX" scripts/sd.ts import "$T" >/dev/null 2>&1 || fail "$WHAT: imported"
cmp -s "$CLAIMS" "$TMP/before" || fail "$WHAT: claims.jsonl changed"

WHAT="an invalid extraction leaves the last valid claims.jsonl in place"
reset; extracted "$T-x001"; perl -pi -e 's/"type":"fact"/"type":"nonsense"/' "$E"; cp "$CLAIMS" "$TMP/before"
! "$TSX" scripts/sd.ts import "$T" >/dev/null 2>&1 || fail "$WHAT: imported"
cmp -s "$CLAIMS" "$TMP/before" || fail "$WHAT: claims.jsonl changed"

# stub_job <role> <out-file> <validate> : dispatch to a stub codex that writes $TMP/output; prints dispatch's exit code
stub_job() { printf '#!/usr/bin/env bash\ncat >/dev/null\ncp "%s" "%s"\n' "$TMP/output" "$2" > "$TMP/codex"; echo job > "$R/raw/p.md"
  local rc=0; CODEX_BIN="$TMP/codex" bash scripts/dispatch.sh codex "$1" "$R/raw/p.md" "$2" --validate "$3" >/dev/null 2>&1 || rc=$?; echo "$rc"; }

WHAT="fresh research holds only the ids and vendor of the worker that ran"
reset; grep -- '-c002"' "$CLAIMS" > "$TMP/output"   # a codex claim
[ "$(stub_job researcher "$CLAIMS" "research:$T")" = 0 ] && [ -e "$CLAIMS.done" ] || fail "$WHAT: a correct claim was refused"
sed -i.bak -e "s/$T-c002/$T-x007/" -e 's/"producer_vendor":"codex"/"producer_vendor":"chatgpt-dr"/' "$TMP/output"
[ "$(stub_job researcher "$CLAIMS" "research:$T")" = 5 ] && [ ! -e "$CLAIMS.done" ] || fail "$WHAT: an import-style claim was accepted"

WHAT="a claim must name the track it is stored in"
reset; perl -pi -e 's/"track":"t1-ingest"/"track":"t2"/ if /-c001"/' "$CLAIMS"
rejects "track t2 must be $T" research

WHAT="a verify job is finished only when every claim it was given has a verdict"
reset; head -1 "$CLAIMS" | sed "s/$T-c001/$T-c003/" >> "$CLAIMS"; "$TSX" scripts/sd.ts blind "$T" >/dev/null; cp "$OUT" "$TMP/output"
[ "$(stub_job verifier "$OUT" "verify:$T")" = 5 ] && [ ! -e "$OUT.done" ] || fail "$WHAT: a partial job was accepted"
perl -pi -e 's/"track":"t1-ingest"/"track":"t2"/ if /-c003"/' "$CLAIMS"; cp "$TMP/output" "$OUT"; "$TSX" scripts/sd.ts done "verify/$T.codex.jsonl" >/dev/null
rejects "claim $T-c003: no verdict" verify

WHAT="skills quote run paths in dispatch commands (external workspaces may contain spaces)"
! grep -nE 'dispatch\.sh (codex|claude|<).* \$D/' skills/*/SKILL.md || fail "$WHAT"

WHAT="every list item in the requirements section needs an R-id"
reset; printf '\n## Functional Requirements\n- Users can export their data\n## Deliverables\n' >> "$BRIEF_FILE"
rejects "brief requirement lines not covered" intake

WHAT="a brief without the configured headings is reported, not silently skipped"
reset; out="$("$TSX" scripts/validate.ts intake 2>&1)" || fail "$WHAT: intake should still pass"
grep -q "requirement bullets were not checked" <<<"$out" || fail "$WHAT"

WHAT="status does not show verify as complete while research is pending"
reset; out="$("$TSX" scripts/sd.ts status)"; grep -q '^✅ verify' <<<"$out" || fail "$WHAT: baseline"
mkdir -p "$R/tracks/t2-new"
out="$("$TSX" scripts/sd.ts status)"; ! grep -q '^✅ verify' <<<"$out" || fail "$WHAT"

echo "✅ regression checks"
