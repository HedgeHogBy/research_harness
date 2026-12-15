---
name: sd-status
description: Show run progress — stages, gates, unresolved conflicts, untraceable numbers in the deck, time plan and vendor usage. Use anytime.
---
# sd-status
Run `npm run status` and show its output, including the **time budget**: if any milestone is overdue, say so first and recommend the cut (switch `mode: lite` in workspace.yaml, drop tracks, fewer backups). Once the rehearsal third has started, recommend only `/sd-qa-drill` and out-loud run-throughs. If `deck/deck.md` exists in the run directory, also run `npm run validate -- deck` and list its "not traceable" lines as untraceable deck numbers. Remind the human to check `/usage` in Claude Code and Codex's own usage status; warn if a big stage (research, verify, design) is about to start with <25% of a 5-hour window left.
