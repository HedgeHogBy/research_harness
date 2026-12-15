// Generate deck/presenter-guide.md from deck.md speaker notes, so the guide never drifts from the notes.
// Notes format (agents/deck-writer.md): talk as "• " beats (blank line between groups) · "If asked: <question>" then "→ <answer>" · "——— metadata ———" then Section/Time/Audience, lens lines, refs.
// Run: npx tsx scripts/presenter-guide.ts   (also run by scripts/deck.sh)
import { readFileSync, writeFileSync } from "node:fs";
import { runDir, workspace } from "./lib.js";

const dir = runDir("deck");
const deck = readFileSync(`${dir}/deck.md`, "utf8").replace(/^---\n[\s\S]*?\n---\n/, "");
const W = workspace();

// What to put on screen / point at, per page (workspace.yaml presenter_show). Speech comes from the notes; this is the visual cue only.
const SHOW: Record<number, string> = W.presenter_show ?? {};
const SHOW_BACKUP = "Answer the question, pointing to the bullets; return to Questions when done.";
const SHOW_FIGURE = "Detail on request only; zoom in on the PDF.";

type S = { n: number; title: string; talk: string; ask: string; section: string; secs: number | null; audience: string; lenses: string[]; structure: string; fullDiagram: string; index: string[] };
const slides: S[] = deck.split(/^---\s*$/m).map((raw, i) => {
  const title = (raw.match(/^#\s+(.+)$/m)?.[1] ?? "").trim();
  const note = raw.match(/<!-- notes:([\s\S]*?)-->/)?.[1] ?? "";
  // Structural slides have no metadata divider: "<optional transition sentence> Structure: title|section|qa|figure".
  const [spoken, meta = ""] = /^——— metadata ———$/m.test(note) ? note.split(/^——— metadata ———$/m) : note.split(/(?=\bStructure:\s*\w)/);
  const askAt = spoken.search(/^If asked:/m);
  const talk = (askAt >= 0 ? spoken.slice(0, askAt) : spoken).trim();
  const ask = askAt >= 0 ? spoken.slice(askAt).replace(/^If asked:\s*/, "").trim() : "";
  const t = meta.match(/Time:\s*(\d+):(\d{2})/);
  return {
    n: i + 1, title, talk, ask,
    section: meta.match(/Section:\s*(\w+)/)?.[1] ?? "",
    secs: t ? +t[1] * 60 + +t[2] : null,
    audience: meta.match(/Audience:\s*([A-Za-z ,]+)/)?.[1].trim() ?? "",
    lenses: meta.split("\n").filter((l) => /^(PO|Eng|CTO):/.test(l.trim())).map((l) => l.trim()),
    structure: meta.match(/Structure:\s*(\w+)/)?.[1] ?? "",
    fullDiagram: meta.match(/Full diagram:\s*backup\s*(\d+)/)?.[1] ?? "",
    index: /^Backup\b/.test(title) ? raw.split("\n").filter((l) => /^- \d+ ·/.test(l)) : [],
  };
});

const mmss = (s: number) => `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
const backupAt = slides.findIndex((s) => /^Backup\b/.test(s.title));
const main = slides.slice(0, backupAt);
const lensName: Record<string, string> = { PO: "Product owner", Eng: "Lead engineer", CTO: "CTO" };

let cum = 0;
const order = main.map((s) => {
  if (s.secs !== null) cum += s.secs;
  return `| ${s.n} | ${s.title.replace(/\|/g, "/")} | ${s.secs !== null ? mmss(s.secs) : "transition"} | ${s.secs !== null ? mmss(cum) : ""} | ${s.audience} |`;
});

const section = (s: S) => {
  const isFigure = s.structure === "figure";
  const isBackup = s.n > backupAt + 1;
  const show = SHOW[s.n] ?? (isFigure ? SHOW_FIGURE : isBackup ? SHOW_BACKUP : "");
  const head = [
    s.secs !== null ? `**Time:** ${mmss(s.secs)}` : "",
    s.audience ? `**Audience:** ${s.audience}` : "",
    s.fullDiagram ? `**Full diagram:** page ${s.fullDiagram}` : "",
  ].filter(Boolean).join(" · ");
  return [
    `### ${s.n} · ${s.title}`,
    head,
    show ? `**Show:** ${show}` : "",
    // Notes are written as "• " beats with blank lines between groups; render them as Markdown lists.
    s.talk ? `**Say:**\n\n${s.talk.replace(/^• /gm, "- ")}` : "",
    s.index.length ? s.index.join("\n") : "",
    s.ask ? (() => { const [q, ...a] = s.ask.split(/\n→\s*/); return `**If asked:** *${q.trim()}*${a.length ? `\n\n${a.join(" ").trim()}` : ""}`; })() : "",
    s.lenses.length ? `**Takeaways:**\n\n${s.lenses.map((l) => { const [w, ...r] = l.split(":"); return `- ${lensName[w] ?? w}: ${r.join(":").trim()}`; }).join("\n")}` : "",
  ].filter(Boolean).join("\n\n");
};

const out = `# ${W.title || W.name} presenter guide

Generated from the speaker notes in \`deck.md\` by \`scripts/presenter-guide.ts\`; edit the notes, not this file. The PDF and PowerPoint carry the same notes.

Pages 1–${backupAt} are the talk. Page ${backupAt + 1} is the appendix index; pages ${backupAt + 2}–${slides.length} are backups, used only when a question calls for one.

**How to rehearse:** "Say" is a speaking cue, not a script to memorize. "Show" is where to point. Keep "If asked" for the discussion.

**Timing:** the timed slides add up to ${mmss(cum)}, with nothing left for the title, dividers, pauses or interruptions. Treat each time as an upper bound and trim in rehearsal.

## Running order

| Page | Slide | Time | Running total | Audience |
|---|---|---|---|---|
${order.join("\n")}

## The talk

${main.map(section).join("\n\n")}

## Appendix

${slides.slice(backupAt).map(section).join("\n\n")}
`;
writeFileSync(`${dir}/presenter-guide.md`, out);
console.log(`presenter-guide.md: ${slides.length} pages, talk ${mmss(cum)}`);
