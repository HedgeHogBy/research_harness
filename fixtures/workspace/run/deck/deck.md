---
marp: true
theme: sd
paginate: true
---

<!-- _class: title -->
# Ingestion is easy; agreeing on 3 vendor formats is the hard part

- 2,000 stations every 30 s <!-- src: brief:3 -->
- Average ingest is only `ingest_avg_ups` updates/s <!-- src: estimate:ingest_avg_ups -->
- Freshness contract via feed ttl <!-- src: claim:t1-ingest-c001 -->

<!-- notes: Section: HLA. Time: 4:00. Audience: all. Lead with the numbers. PO: fresh map · Eng: idempotent upserts · CTO: one service. -->

---

# One normaliser, one Postgres, one map API

![w:900](img/data-flow.svg)

<!-- notes: Section: HLA. Time: 4:00. Audience: Eng, CTO. Walk the flow left to right. Eng: one normaliser per vendor format. CTO: no new infrastructure. -->

---

# Riders see fresh or clearly stale, never wrong

- Freshness measured per station, per minute
- Stale stations shown greyed, not empty

<!-- notes: Section: Deep. Time: 5:00. Audience: PO. PO: what the rider sees when data is late. -->

---

# Idempotent upserts make replays safe

- Key: station + report time; late reports ignored

<!-- notes: Section: Deep. Time: 5:00. Audience: Eng. Eng: replay any feed without double counting. -->

---

# Build the normaliser, buy nothing new

- Three adapters; shared schema; contract tests per vendor

<!-- notes: Section: Deep. Time: 5:00. Audience: CTO, Eng. CTO: no vendor lock-in. Eng: adapters are small and testable. -->

---

# Scale is a non-issue; cost is one small database

- Peak ingest stays small; one Postgres covers it <!-- src: estimate:ingest_peak_ups -->

<!-- notes: Section: Scale. Time: 6:00. Audience: CTO. CTO: cost is dominated by the map API, not ingestion. -->

---

# First two weeks: one vendor live, freshness dashboard

<!-- notes: Section: Close. Time: 1:00. Audience: all. -->

---

<!-- _class: divider -->
# Backup

- 9 · What if a vendor goes silent?
- 10 · Why not a message queue?

---

# Backup: what if a vendor goes silent?

- Show station as stale after 60 s, never as empty

<!-- notes: From red-team finding 1. -->

---

# Backup: why not a message queue?

- No replay or fan-out need at this volume

<!-- notes: Non-chosen option. -->
