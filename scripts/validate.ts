// Contract validator. usage: validate <stage|all>
import { z } from "zod";
import { writeFileSync } from "node:fs";
import { basename } from "node:path";
import { BRIEF, workspace, isLite, runDir, read, exists, ls, readYaml, readJsonl, family, VERDICT_RE, verdictFiles, currentVerdictFiles, tracksList, isDone, isVerified, checkersFor, blindInputs, claimErrors, type Claim } from "./lib.js";

// usage: validate <stage|all> [--track <id>]   (--track: check one track only, as dispatch does after each worker)
const argv = process.argv.slice(2);
// dispatch adds --producer <vendor> (fresh researcher output) or --checker <vendor> (one finished verify job, which must be complete).
const opt = (name: string) => (argv.includes(name) ? argv[argv.indexOf(name) + 1] : undefined);
const ONLY = opt("--track"), PRODUCER = opt("--producer"), CHECKER = opt("--checker");

const errs: string[] = [];
const warns: string[] = [];
const need = (p: string, why = "missing") => { if (!exists(runDir(p))) errs.push(`${p}: ${why}`); return exists(runDir(p)); };
const parse = <T>(schema: z.ZodType<T>, v: unknown, where: string) => {
  const r = schema.safeParse(v);
  if (!r.success) errs.push(`${where}: ${r.error.issues.map((i) => `${i.path.join(".")} ${i.message}`).join("; ")}`);
};

const Assumption = z.object({
  id: z.string().regex(/^A\d+$/), statement: z.string().min(5), rationale: z.string(), impact_if_wrong: z.string(),
  confidence: z.enum(["high", "medium", "low"]), source: z.enum(["brief", "assessment", "research", "interviewer"]),
  status: z.enum(["assumed", "confirmed", "overridden"]).optional(),
  calc_input: z.object({ name: z.string().regex(/^[a-z0-9_]+$/), value: z.number(), unit: z.string() }).optional(),
});
const Verdict = z.object({
  claim_id: z.string(), verdict: z.enum(["supported", "partially", "unsupported", "contradicted", "unverifiable"]),
  evidence_url: z.string(), evidence_quote: z.string(), checker_vendor: z.string(), note: z.string(),
});
const MANDATE_HEADINGS = ["Objective", "Decision served", "Scope", "Out of scope", "Sources to prefer", "Required output", "Stop condition", "Effort budget", "Vendor"];

const tracks = () => (ONLY ? [ONLY] : tracksList());
const allClaims = () => tracksList().flatMap((t) => readJsonl(runDir("tracks", t, "claims.jsonl")).rows as Claim[]);
const allVerdicts = () => currentVerdictFiles().flatMap((f) => readJsonl(runDir("verify", f)).rows as z.infer<typeof Verdict>[]);


// --- requirement coverage helpers ---
const REQ_LINE = /^\s*-\s*\*\*(R\d{2,3})\*\*/;
const W = workspace();
const esc = (x: string) => x.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
// Brief refs are "<brief path>:NN" (or a range); matched on the file name so "docs/x.md:12" and "x.md:12" both count.
const BRIEF_REF = new RegExp(`${esc(basename(W.brief))}:(\\d+)(?:\\s*[-–]\\s*(\\d+))?`, "g");
function requirements(): { id: string; line: string }[] {
  return read(runDir("intake/requirements.md")).split("\n").map((line) => ({ id: line.match(REQ_LINE)?.[1] ?? "", line })).filter((r) => r.id);
}
/** Brief bullets between the workspace requirements_section headings (empty if the brief has no such headings). */
function briefRequirementLines(): number[] {
  const lines = read(BRIEF()).split("\n");
  const { start: from, end: to } = W.requirements_section!;
  const start = lines.findIndex((l) => new RegExp(`^##\\s+${esc(from)}`).test(l));
  const end = lines.findIndex((l) => new RegExp(`^##\\s+${esc(to)}`).test(l));
  if (start < 0 || end < 0) {
    warns.push(`${W.brief}: no "## ${from}" … "## ${to}" headings, so requirement bullets were not checked (set requirements_section in workspace.yaml)`);
    return [];
  }
  const out: number[] = [];
  for (let i = start; i < end; i++) if (/^\s*([-*+]|\d+[.)])\s+\S/.test(lines[i])) out.push(i + 1);
  return out;
}
function coverageRows(): Map<string, { tracks: string; design: string; deck: string; n: number }> {
  const rows = new Map<string, { tracks: string; design: string; deck: string; n: number }>();
  read(runDir("design/coverage.md")).split("\n").forEach((l, i) => {
    const m = l.match(/^\|\s*(R\d{2,3})\s*\|/);
    if (!m) return;
    const c = l.split("|").slice(1, -1).map((x) => x.trim());
    rows.set(m[1], { tracks: c[2] ?? "", design: c[3] ?? "", deck: c[4] ?? "", n: i + 1 });
  });
  return rows;
}
const blank = (v: string) => !v || /^(TBD|-|—|<.*>)$/i.test(v);
function checkCoverage(column: "design" | "deck") {
  if (!need("design/coverage.md", "missing (architect writes it from templates/coverage.md)")) return;
  const rows = coverageRows();
  const ids = new Set(requirements().map((r) => r.id));
  for (const id of ids) {
    const r = rows.get(id);
    if (!r) { errs.push(`design/coverage.md: no row for ${id}`); continue; }
    if (column === "design" && (blank(r.tracks) || blank(r.design))) errs.push(`design/coverage.md:${r.n}: ${id} needs Tracks and Design (or "out of scope: <reason>")`);
    if (column === "deck" && blank(r.deck)) errs.push(`design/coverage.md:${r.n}: ${id} has no Deck entry (slide, backup, Q&A answer, or "not presented: <reason>")`);
  }
  for (const id of rows.keys()) if (!ids.has(id)) errs.push(`design/coverage.md: ${id} is not in intake/requirements.md`);
}


// --- audience helpers ---
const PERSONAS = ["PO", "Eng", "CTO"] as const;
const hasLens = (text: string, who: string) => new RegExp(`(^|[\\s·•(\\-])${who}:[ \\t]*[^\\s·<>]`, "m").test(text);
// structural = title / section-divider / Q&A / backup reference-figure slides tagged "Structure: title|section|qa|figure" in their notes: they count for page
// numbers but not toward the core-slide limit, the 30-minute clock or audience balance.
type Slide = { n: number; title: string; raw: string; notes: string; secs: number | null; audience: string[]; section: string; backup: boolean; structural: boolean };
const SECTION_BUDGET: Record<string, number> = W.deck.sections; // workspace.yaml deck.sections (minutes); "Close" counts toward the last
const SECTION_KEYS = Object.keys(SECTION_BUDGET);
const LAST = SECTION_KEYS[SECTION_KEYS.length - 1];
const MAX_CORE = W.deck.max_core, MAX_BACKUP = W.deck.max_backup;
const SECTION_RE = new RegExp(`Section:\\s*(${[...SECTION_KEYS, "Close"].map(esc).join("|")})\\b`, "i");
function deckSlides(deck: string): Slide[] {
  const body = deck.replace(/^---\n[\s\S]*?\n---\n/, "");
  let inBackup = false;
  return body.split(/^---\s*$/m).map((raw, i) => {
    const title = raw.match(/^#\s+(.+)$/m)?.[1]?.trim() ?? "";
    if (/^backup\b/i.test(title)) inBackup = true;
    const notes = [...raw.matchAll(/<!--([\s\S]*?)-->/g)].map((m) => m[1]).filter((t) => !/^\s*(src:|_class:)/.test(t)).join("\n");
    const t = notes.match(/Time:\s*(\d+):(\d{2})/);
    const aud = notes.match(/Audience:\s*([A-Za-z ,/|+&]+)/)?.[1] ?? "";
    const audience = aud.split(/[\s,/|+&]+/).filter(Boolean).map((a) => (/^all$/i.test(a) ? "all" : a.toUpperCase() === "ENG" ? "Eng" : a.toUpperCase()));
    const sec = notes.match(SECTION_RE)?.[1] ?? "";
    const section = [...SECTION_KEYS, "Close"].find((k) => k.toLowerCase() === sec.toLowerCase()) ?? "";
    const structural = /Structure:\s*(title|section|qa|figure)\b/i.test(notes);
    return { n: i + 1, title, raw, notes, secs: t ? +t[1] * 60 + +t[2] : null, audience, section, backup: inBackup, structural };
  }).filter((sl) => sl.title || sl.notes);
}
function checkAudience(deck: string) {
  const slides = deckSlides(deck);
  const core = slides.filter((s) => !s.backup && !s.structural);
  const minutes: Record<string, number> = { PO: 0, Eng: 0, CTO: 0 };
  let total = 0, allSecs = 0;
  const sectionSecs: Record<string, number> = Object.fromEntries(SECTION_KEYS.map((k) => [k, 0]));
  if (core.length > MAX_CORE) errs.push(`deck.md: ${core.length} core slides (max ${MAX_CORE}); move detail to backup`);
  const rows: string[] = [];
  for (const sl of core) {
    const where = `deck.md slide ${sl.n} "${sl.title.slice(0, 40)}"`;
    if (sl.secs === null) errs.push(`${where}: notes need "Time: m:ss"`);
    if (!sl.section) errs.push(`${where}: notes need "Section: ${[...SECTION_KEYS, "Close"].join("|")}"`);
    else sectionSecs[sl.section === "Close" ? LAST : sl.section] += sl.secs ?? 0;
    if (!sl.audience.length) { errs.push(`${where}: notes need "Audience: PO|Eng|CTO" (primary audience, 1–2) or "all"`); continue; }
    const bad = sl.audience.filter((a) => a !== "all" && !(PERSONAS as readonly string[]).includes(a));
    if (bad.length) errs.push(`${where}: unknown audience ${bad.join(", ")} (use PO, Eng, CTO or all)`);
    const tagged = sl.audience.includes("all") ? [] : sl.audience.filter((a) => (PERSONAS as readonly string[]).includes(a));
    for (const who of tagged) if (!hasLens(sl.notes, who)) errs.push(`${where}: tagged ${who} but notes have no "${who}: <takeaway>" line`);
    if (tagged.length > 2) warns.push(`${where}: ${tagged.length} audiences; if everyone must follow it use "all", otherwise pick the primary 1–2`);
    const secs = sl.secs ?? 0;
    total += secs;
    const who = sl.audience.includes("all") ? [...PERSONAS] : tagged;
    if (sl.audience.includes("all")) allSecs += secs;
    for (const w of who) minutes[w] += secs;
    rows.push(`| ${sl.n} | ${sl.section} | ${sl.title.replace(/\|/g, "/").slice(0, 60)} | ${sl.audience.join(", ")} | ${Math.floor(secs / 60)}:${String(secs % 60).padStart(2, "0")} |`);
  }
  const pct = (x: number) => (total ? Math.round((100 * x) / total) : 0);
  for (const w of PERSONAS) if (total && pct(minutes[w]) < 20) warns.push(`audience balance: ${w} is primary for only ${pct(minutes[w])}% of core time (aim ≥20%)`);
  if (total && pct(allSecs) > 40) warns.push(`audience balance: ${pct(allSecs)}% of core time is tagged "all"; most slides should name a primary audience`);
  const mmss = (x: number) => `${Math.floor(x / 60)}:${String(x % 60).padStart(2, "0")}`;
  for (const [sec, mins] of Object.entries(SECTION_BUDGET))
    if (Math.abs(sectionSecs[sec] - mins * 60) > 60) errs.push(`deck.md: section ${sec}${sec === LAST ? " (+Close)" : ""} is ${mmss(sectionSecs[sec])}, brief allots ${mins}:00 (±1 min)`);
  // Backup appendix (iceberg): first backup slide is the index and must list every other backup slide's page number.
  const backup = slides.filter((s) => s.backup);
  if (!backup.length) warns.push("deck.md: no backup appendix (# Backup index + backup slides)");
  else {
    const [index, ...rest] = backup;
    const answers = rest.filter((b) => !b.structural); // "Structure: figure" reference diagrams are indexed but not capped
    if (answers.length > MAX_BACKUP) errs.push(`deck.md: ${answers.length} backup slides (max ${MAX_BACKUP}); keep the most likely questions, move the rest to coverage.md answers`);
    const indexText = index.raw.replace(/<!--[\s\S]*?-->/g, "");
    const missing = rest.filter((b) => !new RegExp(`(^|\\D)${b.n}(\\D|$)`).test(indexText.replace(/^#.*$/m, "")));
    if (missing.length) errs.push(`deck.md: backup index (slide ${index.n}) must list page numbers of every backup slide; missing ${missing.map((b) => b.n).join(", ")}`);
  }
  if (exists(runDir("deck"))) writeFileSync(runDir("deck/audience-balance.md"), `# Audience balance (generated by validate deck)

| Slide | Section | Headline | Audience | Time |
|---|---|---|---|---|
${rows.join("\n")}

| Persona | Primary for (min) | Share of core time |
|---|---|---|
${PERSONAS.map((w) => `| ${w} | ${(minutes[w] / 60).toFixed(1)} | ${pct(minutes[w])}% |`).join("\n")}

| Section | Time | Brief allots |
|---|---|---|
${Object.entries(SECTION_BUDGET).map(([k, m]) => `| ${k}${k === LAST ? " + Close" : ""} | ${mmss(sectionSecs[k])} | ${m}:00 |`).join("\n")}

Core: ${core.length} slides, ${(total / 60).toFixed(1)} min · backup: ${Math.max(0, slides.filter((x) => x.backup).length - 1)} slides + index · tagged "all": ${pct(allSecs)}% · slides with "all" count toward every persona.
`);
}

const checks: Record<string, () => void> = {
  intake() {
    if (need("intake/requirements.md")) {
      const reqs = requirements();
      if (!reqs.length) errs.push(`intake/requirements.md: no requirement ids (lines like "- **R01** [FR] … — ${W.brief}:26")`);
      const cited = new Set<number>();
      const seenIds = new Set<string>();
      for (const r of reqs) {
        if (seenIds.has(r.id)) errs.push(`intake/requirements.md: duplicate id ${r.id}`);
        seenIds.add(r.id);
        const refs = [...r.line.matchAll(BRIEF_REF)];
        if (!refs.length) errs.push(`intake/requirements.md: ${r.id} has no brief line ref`);
        for (const m of refs) for (let n = +m[1]; n <= +(m[2] ?? m[1]); n++) cited.add(n);
      }
      const missed = briefRequirementLines().filter((n) => !cited.has(n));
      if (missed.length) errs.push(`intake/requirements.md: brief requirement lines not covered by any R-id: ${missed.join(", ")}`);
    }
    need("intake/questions.md"); need("intake/difficulty-map.md");
    if (need("intake/assumptions.yaml")) {
      const a = readYaml<unknown[]>(runDir("intake/assumptions.yaml"));
      if (!Array.isArray(a)) errs.push("intake/assumptions.yaml: must be a YAML list");
      else a.forEach((x, i) => parse(Assumption, x, `assumptions.yaml[${i}]`));
    }
  },
  decompose() {
    const t = tracks();
    if (t.length < 1) errs.push("tracks/: no tracks");
    need("tracks/README.md");
    const mapped = [read(runDir("tracks/README.md")), ...t.map((id) => read(runDir("tracks", id, "mandate.md")))].join("\n");
    for (const r of requirements()) if (!new RegExp(`\\b${r.id}\\b`).test(mapped)) errs.push(`${r.id}: not in any mandate or in tracks/README.md "Not researched"`);
    for (const id of t) {
      const m = read(runDir("tracks", id, "mandate.md"));
      if (!m) { errs.push(`tracks/${id}/mandate.md: missing`); continue; }
      for (const h of MANDATE_HEADINGS) if (!new RegExp(`^##\\s+${h}`, "mi").test(m)) errs.push(`tracks/${id}/mandate.md: missing "## ${h}"`);
    }
  },
  research() {
    for (const id of tracks()) {
      const { rows, errors } = readJsonl(runDir("tracks", id, "claims.jsonl"));
      errs.push(...errors);
      if (!rows.length) errs.push(`tracks/${id}/claims.jsonl: no claims`);
      errs.push(...claimErrors(id, rows, `tracks/${id}/claims.jsonl`));
      if (PRODUCER) (rows as { id?: string; producer_vendor?: string }[]).forEach((r, i) => {
        if (!r.id?.startsWith(`${id}-c`) || r.producer_vendor !== PRODUCER)
          errs.push(`tracks/${id}/claims.jsonl:${i + 1}: a researcher on ${PRODUCER} writes ids ${id}-c001… with producer_vendor ${PRODUCER} (got ${r.id}, ${r.producer_vendor})`);
      });
      const ids = (rows as { id?: string }[]).map((r) => r.id);
      // A re-run of the researcher rewrites claims.jsonl; imported claims must be copied in again.
      if (!ONLY && isDone(`tracks/${id}/claims.external.jsonl`)) {
        const lost = (readJsonl(runDir("tracks", id, "claims.external.jsonl")).rows as { id: string }[]).filter((r) => !ids.includes(r.id));
        if (lost.length) errs.push(`tracks/${id}: ${lost.length} imported claims are not in claims.jsonl (npm run sd -- import ${id})`);
      }
      // Stage-level check (not the per-worker one): unfinished/interrupted tracks have no .done marker.
      if (!ONLY && !isDone(`tracks/${id}/claims.jsonl`)) errs.push(`tracks/${id}: not marked done (interrupted or never run; re-run /sd-research ${id}, or 'npm run sd -- done tracks/${id}/claims.jsonl' after fixing by hand)`);
    }
  },
  verify() {
    if (isLite()) return; // lite mode: no cross-vendor verification stage
    const claimsById = new Map(allClaims().map((c) => [c.id, c]));
    const seen = new Map<string, string>();
    for (const f of verdictFiles()) {
      const [, track, fileVendor] = f.match(VERDICT_RE)!;
      if ((ONLY && track !== ONLY) || (CHECKER && fileVendor !== CHECKER)) continue;
      // Finished verdicts on claims that have changed since: not checked here, reported as pending below.
      if (isDone(`verify/${f}`) && !isVerified(track, fileVendor)) continue;
      const { rows, errors } = readJsonl(runDir("verify", f));
      errs.push(...errors);
      rows.forEach((r, i) => {
        const where = `verify/${f}:${i + 1}`;
        parse(Verdict, r, where);
        const v = r as z.infer<typeof Verdict>;
        const c = claimsById.get(v.claim_id);
        if (!c) errs.push(`${where}: unknown claim_id ${v.claim_id}`);
        else if (c.track !== track) errs.push(`${where}: claim ${v.claim_id} belongs to track ${c.track}`);
        else if (family(c.producer_vendor) === family(v.checker_vendor)) errs.push(`${where}: checker ${v.checker_vendor} is same vendor as producer ${c.producer_vendor}`);
        if (family(v.checker_vendor ?? "") !== fileVendor) errs.push(`${where}: checker_vendor ${v.checker_vendor} does not match file vendor ${fileVendor}`);
        if (seen.has(v.claim_id)) errs.push(`${where}: duplicate verdict for ${v.claim_id} (also in ${seen.get(v.claim_id)})`);
        seen.set(v.claim_id, where);
      });
    }
    // Every claim the checker was given needs a verdict, whatever the claim's own fields say.
    const complete = (blindText: string) => {
      for (const l of blindText.split("\n").filter(Boolean)) { const { id } = JSON.parse(l) as { id: string }; if (!seen.has(id)) errs.push(`claim ${id}: no verdict`); }
    };
    if (ONLY && CHECKER) complete(read(runDir("verify/input", `${ONLY}.${CHECKER}.jsonl`)));
    if (ONLY) return; // per-worker check stops here; completeness is a stage-level check
    for (const t of tracksList()) for (const c of checkersFor(t))
      if (!isVerified(t, c)) errs.push(`verify/${t}.${c}.jsonl: not done, or the claims changed since it was checked (re-run /sd-verify ${t})`);
    for (const t of tracksList()) for (const [c, text] of Object.entries(blindInputs(t))) if (isVerified(t, c)) complete(text);
  },
  merge() {
    ["merge/ledger.md", "merge/conflicts.md", "merge/open-questions.md"].forEach((p) => need(p));
    ["scope", "glossary", "source-capabilities", "quality-freshness", "workload-scenarios"].forEach((p) => need(`merge/pack/${p}.md`));
    if (need("design/slot-selection.md") && !/^## Human decision/m.test(read(runDir("design/slot-selection.md"))))
      errs.push('design/slot-selection.md: missing "## Human decision"');
  },
  design() {
    need("design/options.md"); need("design/three-lenses.md");
    checkCoverage("design");
    const adrs = ls(runDir("design/adr"), (n) => n.endsWith(".md"));
    if (!adrs.length) errs.push("design/adr/: no ADRs");
    const lensDoc = read(runDir("design/three-lenses.md"));
    for (const f of adrs) {
      const text = read(runDir("design/adr", f));
      if (!/^Status:\s*(Proposed|Accepted|Rejected|Superseded)\b/m.test(text)) errs.push(`design/adr/${f}: bad or missing "Status:"`);
      // Decisions affect everyone, so every ADR explains itself to all three personas (slides, by contrast, are targeted).
      const lenses = text.split(/^## Three lenses/m)[1] ?? "";
      for (const who of PERSONAS) if (!hasLens(lenses, who)) errs.push(`design/adr/${f}: "## Three lenses" needs a filled "${who}:" line`);
      const num = f.match(/^(\d{3})/)?.[1];
      if (num && !new RegExp(`^###\\s+ADR-${num}\\b`, "m").test(lensDoc)) errs.push(`design/three-lenses.md: missing "### ADR-${num}"`);
    }
    if (!ls(runDir("design/diagrams"), (n) => n.endsWith(".mmd")).length) errs.push("design/diagrams/: no .mmd diagrams");
  },
  estimate() { need("design/estimates.md", "missing (npm run estimate)"); },
  redteam() { if (need("redteam/findings.md") && !/\|.*severity/i.test(read(runDir("redteam/findings.md")))) errs.push("redteam/findings.md: findings table missing"); },
  deck() {
    const deck = read(runDir("deck/deck.md"));
    if (!deck) { errs.push("deck/deck.md: missing"); return; }
    if (!/^marp:\s*true/m.test(deck)) errs.push("deck/deck.md: front-matter needs marp: true");
    checkCoverage("deck");
    checkAudience(deck);
    // Allowed numbers: brief, assumptions, estimates, supported/partially claims.
    // Lite mode has no verdicts: every cited claim counts (the deck is only as good as the single research pass).
    const supported = isLite() ? new Set(allClaims().map((c) => c.id)) : new Set(allVerdicts().filter((v) => v.verdict === "supported" || v.verdict === "partially").map((v) => v.claim_id));
    const corpus = [read(BRIEF()), read(runDir("intake/assumptions.yaml")), read(runDir("design/estimates.md")),
      ...allClaims().filter((c) => supported.has(c.id)).map((c) => c.claim)].join("\n");
    const nums = (s: string) => (s.match(/\d[\d,]*(?:\.\d+)?/g) ?? []).map((n) => n.replace(/,/g, ""));
    const allowed = new Set(nums(corpus));
    const estimateNames = new Set([...read(runDir("design/estimates.md")).matchAll(/`([a-z0-9_]+)`/g)].map((m) => m[1]));
    const briefLines = read(BRIEF()).split("\n").length;
    const body = deck.replace(/^---[\s\S]*?\n---/, "").replace(/```[\s\S]*?```/g, "");
    body.split("\n").forEach((line, i) => {
      for (const m of line.matchAll(/<!--\s*src:\s*([^>]*?)-->/g))
        for (const ref of m[1].split("|").map((s) => s.trim()).filter(Boolean)) {
          const [kind, val] = ref.split(":").map((s) => s.trim());
          const ok = kind === "estimate" ? estimateNames.has(val) : kind === "claim" ? supported.has(val) : kind === "brief" ? +val >= 1 && +val <= briefLines : kind === "assumption";
          if (!ok) errs.push(`deck.md:${i + 1}: ${kind === "claim" ? `${ref} is unknown or has no current supporting verdict` : `unknown src ${ref}`}`);
        }
      // Page references (backup index entries "- 21 · …" and "backup 21" pointers) are slide numbers, not claims.
      const visible = line.replace(/<!--[\s\S]*?-->/g, "").replace(/!\[[^\]]*\]\([^)]*\)/g, "")
        .replace(/^- \d+ · /, "- ").replace(/\b(backup|page) \d+\b/gi, "$1")
        .replace(/\bTime:\s*\d+:\d{2}\b/g, ""); // "Section: … · Time: 4:45 · Audience: …" in the notes metadata
      if (/^\s*(Time:|Refs:|<!--)/.test(visible)) return; // Refs: lines in notes metadata hold ids (claims, ADRs, brief lines), not claims
      const hasSrc = /<!--\s*src:/.test(line);
      for (const n of nums(visible)) if (+n >= 10 && !allowed.has(n) && !hasSrc) errs.push(`deck.md:${i + 1}: number ${n} not traceable (add <!-- src: … --> or an estimate/claim)`);
    });
  },
  qa() {
    const drills = ls(runDir("qa"), (n) => /^drill-\d+\.md$/.test(n));
    if (!drills.length) errs.push("qa/: no drill-<n>.md");
    for (const f of drills) {
      const t = read(runDir("qa", f));
      if (!/^Persona:\s*\S/m.test(t)) errs.push(`qa/${f}: each question needs a "Persona: PO|Eng|CTO|Panel" line`);
      if (!/^## Score by persona/m.test(t)) errs.push(`qa/${f}: missing "## Score by persona" summary`);
    }
  },
};

const stage = argv[0] && !argv[0].startsWith("--") ? argv[0] : "all";
const stages = stage === "all" ? Object.keys(checks) : [stage];
for (const s of stages) {
  if (!checks[s]) { console.error(`unknown stage ${s}; one of: ${Object.keys(checks).join(", ")}, all`); process.exit(2); }
  const before = errs.length;
  checks[s]();
  console.log(`${errs.length === before ? "✅" : "❌"} ${s}`);
}
if (warns.length) console.warn(warns.map((w) => "  ⚠ " + w).join("\n"));
if (errs.length) { console.error(errs.map((e) => "  - " + e).join("\n")); process.exit(1); }
