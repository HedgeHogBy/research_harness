import { createHash } from "node:crypto";
import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { homedir } from "node:os";
import { isAbsolute, join, relative, resolve } from "node:path";
import YAML from "yaml";
import { z } from "zod";

export const ROOT = new URL("..", import.meta.url).pathname.replace(/\/$/, "");

// ---------------------------------------------------------------------------------------------
// Workspace = one research subject: its brief, optional assessment, workspace.yaml, estimate formulas and runs/.
// Lives under <repo>/workspaces/<name>/ by default, or in any external folder:
//   - $SD_WORKSPACES_DIR (or `sd init <name> --dir <parent>`) picks the parent folder for new workspaces;
//   - workspaces/CURRENT holds a name (= <repo>/workspaces/<name>) or an absolute path (external workspace);
//   - $SD_WORKSPACE (path) overrides CURRENT for one command.
// ---------------------------------------------------------------------------------------------
const expandHome = (p: string) => (p === "~" || p.startsWith("~/") ? join(homedir(), p.slice(1)) : p);
/** Absolute path; relative paths resolve against the repo root. */
export const absPath = (p: string) => resolve(ROOT, expandHome(p));
export const INTERNAL_WS_ROOT = join(ROOT, "workspaces");
export const CURRENT_FILE = join(INTERNAL_WS_ROOT, "CURRENT");
/** Default parent folder for workspaces created or selected by bare name. */
export const workspacesRoot = () => (process.env.SD_WORKSPACES_DIR ? absPath(process.env.SD_WORKSPACES_DIR) : INTERNAL_WS_ROOT);
/** A bare name means <workspacesRoot>/<name>; anything with a slash or ~ is a path. */
export const resolveWorkspace = (ref: string) => (/[\/~]/.test(ref) || ref === "." || ref === ".." ? absPath(ref) : join(workspacesRoot(), ref));
export const isExternal = (dir: string) => relative(ROOT, dir).startsWith("..") || isAbsolute(relative(ROOT, dir));

export type WorkspaceCfg = {
  name: string;
  title: string;
  brief: string; // relative to the workspace; also the citation prefix: "<brief>:NN"
  assessment?: string;
  mode: "full" | "lite";
  prep_hours?: number;
  started_at?: string;
  requirements_section?: { start: string; end: string };
  deck: { theme_css?: string; max_core: number; max_backup: number; sections: Record<string, number> };
  panel?: string;
  defaults?: string;
  presenter_show?: Record<number, string>;
};

const DEFAULTS: WorkspaceCfg = {
  name: "", title: "", brief: "brief.md", mode: "full",
  requirements_section: { start: "Functional Requirements", end: "Deliverables" },
  deck: { max_core: 12, max_backup: 15, sections: { HLA: 8, Deep: 15, Scale: 7 } },
};

export function workspaceDir(): string {
  const env = process.env.SD_WORKSPACE;
  if (env) return absPath(env);
  if (!existsSync(CURRENT_FILE)) throw new Error("No current workspace. Create one: npm run sd -- init <name> [--dir <folder>]  (or: npm run sd -- use <name|path>)");
  const cur = readFileSync(CURRENT_FILE, "utf8").trim();
  return isAbsolute(cur) ? cur : join(INTERNAL_WS_ROOT, cur);
}
export const WS = (...p: string[]) => join(workspaceDir(), ...p);
/** Repo-relative path for files inside the repo, absolute path for files in an external workspace. */
export const rel = (p: string) => { const a = resolve(ROOT, p); return isExternal(a) ? a : relative(ROOT, a) || "."; };

let cfgCache: WorkspaceCfg | null = null;
export function workspace(): WorkspaceCfg {
  if (cfgCache) return cfgCache;
  const f = WS("workspace.yaml");
  if (!existsSync(f)) throw new Error(`${rel(f)} missing (npm run sd -- init <name> writes one)`);
  const y = (YAML.parse(readFileSync(f, "utf8")) ?? {}) as Partial<WorkspaceCfg>;
  cfgCache = {
    ...DEFAULTS, ...y,
    requirements_section: { ...DEFAULTS.requirements_section!, ...(y.requirements_section ?? {}) },
    deck: { ...DEFAULTS.deck, ...(y.deck ?? {}), sections: y.deck?.sections ?? DEFAULTS.deck.sections },
  };
  return cfgCache;
}
export const BRIEF = () => WS(workspace().brief);
export const isLite = () => workspace().mode === "lite";

export function runId(): string {
  if (process.env.SD_RUN) return process.env.SD_RUN;
  const p = WS("runs", "CURRENT");
  if (!existsSync(p)) throw new Error("No current run. Start one: npm run sd -- new <run-id>");
  return readFileSync(p, "utf8").trim();
}
export const runDir = (...p: string[]) => WS("runs", runId(), ...p);

export const read = (p: string) => (existsSync(p) ? readFileSync(p, "utf8") : "");
export const exists = (p: string) => existsSync(p);
export const ls = (dir: string, filter: (n: string) => boolean = () => true) =>
  existsSync(dir) ? readdirSync(dir).filter(filter).sort() : [];
export const isDir = (p: string) => existsSync(p) && statSync(p).isDirectory();
export const readYaml = <T = unknown>(p: string): T => YAML.parse(read(p)) as T;

export function readJsonl(p: string): { rows: unknown[]; errors: string[] } {
  const rows: unknown[] = [];
  const errors: string[] = [];
  read(p).split("\n").forEach((line, i) => {
    if (!line.trim()) return;
    try { rows.push(JSON.parse(line)); } catch { errors.push(`${p}:${i + 1} invalid JSON`); }
  });
  return { rows, errors };
}

/** Claude-family vs GPT-family, so "opposite vendor" works for Deep Research imports too. */
export function family(vendor: string): "claude" | "codex" | "other" {
  if (/^claude/.test(vendor)) return "claude";
  if (/^(codex|chatgpt|gpt|openai)/.test(vendor)) return "codex";
  return "other";
}
export const opposite = (vendor: string) => (family(vendor) === "claude" ? "codex" : "claude");

/** Verdict files are one per (track, checker vendor): verify/<track>.<claude|codex>.jsonl. Inputs live in verify/input/. */
export const VERDICT_RE = /^([^.]+)\.(claude|codex)\.jsonl$/;
export const verdictFiles = () => ls(runDir("verify"), (n) => VERDICT_RE.test(n));
export const tracksList = () => ls(runDir("tracks"), (n) => isDir(runDir("tracks", n)));
/** A step is complete only when dispatch (or the human via `sd done`) wrote <file>.done after a validated success. */
export const isDone = (relPath: string) => existsSync(runDir(relPath + ".done"));
/** Checker vendors a track needs: the opposite family of each claim's producer. */
export function checkersFor(track: string): string[] {
  const rows = readJsonl(runDir("tracks", track, "claims.jsonl")).rows as { producer_vendor?: string }[];
  return [...new Set(rows.map((r) => opposite(r.producer_vendor ?? "")))].sort();
}

/**
 * Claim ids: <track>-c<n> from the researcher (producer_vendor claude|codex), <track>-x<n> from an imported report
 * (producer_vendor = the report's vendor, e.g. chatgpt-dr). Returns what is wrong, or "" if the id fits its producer.
 */
export function claimIdProblem(track: string, r: { id?: string; producer_vendor?: string }): string {
  const kind = r.id?.startsWith(`${track}-`) ? r.id.slice(track.length + 1).match(/^([cx])\d+$/)?.[1] : undefined;
  if (!kind) return `id ${r.id} must look like ${track}-c001 (or ${track}-x001 for an imported report)`;
  const native = r.producer_vendor === "claude" || r.producer_vendor === "codex";
  if (kind === "x" && native) return `id ${r.id}: -x ids are reserved for imported reports, but producer_vendor is ${r.producer_vendor}`;
  if (kind === "c" && !native) return `id ${r.id}: an imported claim (producer_vendor ${r.producer_vendor}) needs an -x id`;
  return "";
}

export const Claim = z.object({
  id: z.string(), track: z.string(), claim: z.string().min(5),
  type: z.enum(["fact", "number", "vendor_limit", "legal", "recommendation", "assumption"]),
  source: z.string(), quote: z.string(), retrieved_at: z.string(), producer_vendor: z.string().min(2),
  confidence: z.enum(["high", "medium", "low"]),
}).refine((c) => c.type === "assumption" || (c.source.length > 0 && c.quote.length > 0), "non-assumption claims need source + quote");
export type Claim = z.infer<typeof Claim>;
/** Everything wrong with the claims of one track (schema, ids, track field, duplicates). `where` = file name for messages. */
export function claimErrors(track: string, rows: unknown[], where: string): string[] {
  const errors: string[] = [];
  const seen = new Set<unknown>();
  rows.forEach((row, i) => {
    const r = (row ?? {}) as { id?: string; track?: string; producer_vendor?: string };
    const parsed = Claim.safeParse(row);
    if (!parsed.success) errors.push(`${where}:${i + 1}: ${parsed.error.issues.map((x) => `${x.path.join(".")} ${x.message}`).join("; ")}`);
    const p = claimIdProblem(track, r);
    if (p) errors.push(`${where}:${i + 1}: ${p}`);
    if (r.track !== track) errors.push(`${where}:${i + 1}: track ${r.track} must be ${track}`);
    if (seen.has(r.id)) errors.push(`${where}:${i + 1}: duplicate claim id ${r.id}`);
    seen.add(r.id);
  });
  return errors;
}

/** What each checker vendor of a track may see (id/claim/type/source only), as the exact text of its verify/input file. */
export function blindInputs(track: string): Record<string, string> {
  const by: Record<string, string> = {};
  for (const r of readJsonl(runDir("tracks", track, "claims.jsonl")).rows as Record<string, string>[]) {
    const c = opposite(r.producer_vendor ?? "");
    by[c] = (by[c] ?? "") + JSON.stringify({ id: r.id, claim: r.claim, type: r.type, source: r.source }) + "\n";
  }
  return by;
}
export const claimsHash = (blindText: string) => createHash("sha256").update(blindText).digest("hex").slice(0, 16);
/**
 * Verdicts count only for the claims they were made on: the .done marker of a verdict file holds claims=<hash of the
 * blinded claims>. Re-researching a track, importing a report or editing a claim changes the hash, so the check is pending again.
 */
export function isVerified(track: string, checker: string): boolean {
  const input = blindInputs(track)[checker];
  const marker = read(runDir("verify", `${track}.${checker}.jsonl.done`));
  return !!input && marker.match(/^claims=(\w+)$/m)?.[1] === claimsHash(input);
}
/** Verdict files whose verdicts are finished and match the current claims. */
export const currentVerdictFiles = () => verdictFiles().filter((f) => { const [, t, c] = f.match(VERDICT_RE)!; return isVerified(t, c); });

/** Estimate formula; workspaces export `default: Formula[]` from estimate.formulas.ts. */
export type Formula = { name: string; unit: string; uses: string[]; f: (v: Record<string, number>) => number; why: string };
export const GB = 1e9, DAY = 86_400, MONTH = 30;
