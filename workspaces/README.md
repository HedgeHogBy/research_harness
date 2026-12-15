# Workspaces

One folder per research subject, committed in this repo (or kept in an external folder: `npm run sd -- init <name> --dir <folder>`, or set `SD_WORKSPACES_DIR`). The root `.gitignore` keeps only the human decisions and the
verified knowledge; raw transcripts, blinded verifier inputs and rendered deck files stay local.
`npm run export` publishes the harness without any workspace.

```
workspaces/<name>/
  workspace.yaml          # title, brief path, mode (full|lite), prep_hours, deck sections, panel, defaults
  brief.md                # the research brief, verbatim (cited as brief.md:NN)
  assessment.md           # optional: your own first take
  estimate.formulas.ts    # the calculator's formulas (copied from templates/, extend per domain)
  seed-tracks.md          # optional: overrides templates/seed-tracks.md
  runs/<run-id>/          # pipeline outputs
```

`workspaces/CURRENT` names the active one: a name here or an absolute path (`npm run sd -- use <name|path>`); `SD_WORKSPACE=<path>` overrides it.
