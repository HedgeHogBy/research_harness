---
name: sd-spec-review
description: Review the harness contracts (skills, agent roles, templates, config, AGENTS.md, README) in a fresh Codex or Antigravity CLI process. Checks them against the AGENTS.md principles, each other and what the scripts really do. Use after adding or editing a skill or role, or to check that docs and scripts still agree. For scripts, use /sd-arch-review.
---
# sd-spec-review
Same reviewer and launcher as `/sd-arch-review` (`agents/reviewer.md`, `scripts/review.sh`); only the scope and the model differ (`<vendor>_model_spec` in `config/models.yaml`). It reviews how the harness is specified, never the output of a research run: for that, use `npm run validate`, `/sd-verify` or `/sd-redteam`.

1. Pick the scope:
   - one skill with its roles, templates and scripts (the usual case after an edit): `npm run review -- skill <name>` (`ls skills`)
   - all contracts and docs: `npm run review -- specs`
   - after fixes, and only after the user approves a second run: `npm run review -- recheck reviews/<file>.md` (add `--base <ref>` if it exits `2` because it can't find the commit)

   Add `--focus "<concern>"` when the user names one, `--vendor agy` for Antigravity.
2. Run it **in the background** and wait. Exit codes are the same as in `/sd-arch-review`.
3. **Deviations first.** Read the review's last line, `CONTRACT_DEVIATIONS: code=… spec=… doc=… high=…`. If `code` or `spec` is above 0, open your reply with a ⚠ line and list every bullet under `## ⚠ Deviations from AGENTS.md` verbatim. If the line is missing, say so and read `## Rule traceability` yourself.
4. Then give the verdict, the H/M findings and the H/M rows of `## Contract quality`. **Check each H finding yourself.** For each one, propose which side should change: the skill or role, the script, or the docs. The human decides.
5. After edits that add or rename a skill or role, run `npm run sync`.
