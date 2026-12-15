# Seed research tracks (generic; a workspace `seed-tracks.md` overrides this file)
The decomposer adapts, merges, splits or drops these. Topics are leads to verify, not facts. Every requirement id in `intake/requirements.md` must map to at least one track (or be listed as "covered by assumption/out of scope" with a reason). Fill "Brief lines" with `<brief>:NN` refs.

| Track | Key questions | Decision it enables | Brief lines |
|---|---|---|---|
| T1 Data sources & acquisition | Where the data comes from (feeds, partners, public sources), standards and APIs, update mechanisms, rate limits, pricing, usage and display rules, coverage gaps | Direct vs. aggregator vs. hybrid; connector contract; achievable freshness | |
| T2 Data model & quality | Core entities and identifiers, duplicates and inconsistent records, history and retention, how "accurate" and "fresh" are measured | System of record, history design, quality metrics | |
| T3 Read path: search, query & ranking | Query patterns and indexing at the stated scale, latency targets, ranking or recommendations, index freshness | Serving architecture; deep-dive candidate | |
| T4 Write path & events | Ingestion topology, idempotency, ordering, replay, CDC/outbox, notification fan-out and delivery guarantees | Where a log/queue earns its place; deep-dive candidate | |
| T5 Serving, caching & media | Cache layers and invalidation, CDN, large objects and media pipelines | Caching strategy; media build vs. buy | |
| T6 Scale, availability & cost | Peaks (daily, weekly, seasonal), multi-region and data locality, storage tiering, managed-service pricing, availability budget | Scaling slot; capacity and cost estimates | |
| T7 Compliance & partners | Privacy and sector regulation named in the brief, partner integration patterns, explainability or audit duties | Compliance boundaries; build vs. buy for regulated parts | |
| T8 Domain-specific capabilities | The brief's distinctive features (ML scoring, marketplaces, analytics…): approaches, precompute vs. on-demand, build vs. buy | Design of the capability most likely to be probed | |
