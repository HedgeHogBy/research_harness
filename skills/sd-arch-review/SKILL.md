---
name: sd-arch-review
description: Code and architecture review of the harness itself (scripts/, and any contracts in the diff) in a fresh Codex or Antigravity CLI process, against AGENTS.md and README.md. Use before committing a harness change, or when asked for a code or architecture review. For skills, roles and docs only, use /sd-spec-review. To attack a research design, use /sd-redteam.
---
# sd-arch-review
Role `agents/reviewer.md`, run by `scripts/review.sh` as a separate console process, so it never sees this session. Vendor and models: `config/models.yaml` (default Codex; `--vendor agy` for Antigravity). It needs no workspace or run.

1. Pick the scope from the request (default: current branch and working tree vs the base branch; with no commits yet, every harness file):
   `npm run review` · `npm run review -- last` · `npm run review -- commit <ref>` · `npm run review -- range a..b` · `npm run review -- full`.
   Add `--focus "<concern>"` when the user names one.
   After fixes, and only after the user approves a second run: `npm run review -- recheck reviews/<file>.md`. It checks only the H/M findings of that review against the changes since its commit. If the script can't find that commit it exits `2`: ask the user for it and add `--base <ref>`.
2. Run it **in the background** (it takes several minutes) and wait. Don't start a second review of the same scope meanwhile.
3. Exit codes: `0` ok, the script prints the path `reviews/<stamp>-<scope>.md`. `2` usage, or agy refused because brief content is reachable: offer `--vendor codex`. `3` quota: tell the user; no other vendor or model without approval. `4` CLI missing: set `CODEX_BIN` or `AGY_BIN`. `6` deviations found (only with `--strict`; the review exists). `1` error: show the end of `reviews/raw/*.log`.
4. **Deviations first.** Read the review's last line, `CONTRACT_DEVIATIONS: code=… spec=… doc=… high=…`. If `code` or `spec` is above 0, open your reply with a ⚠ line and list every bullet under `## ⚠ Deviations from AGENTS.md` verbatim. If the line is missing, say so and read `## Rule traceability` yourself.
5. Then give the verdict and the H/M findings. **Check each H finding against the code yourself**; the reviewer can be wrong. Offer fixes; the human decides which to apply, and whether the code, the contract or AGENTS.md should change.

Don't run the reviewer as an in-session subagent unless both CLIs are unavailable and the user agrees.
