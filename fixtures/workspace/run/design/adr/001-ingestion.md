# ADR-001: Poll-and-normalise ingestion

Status: Accepted
Date: YYYY-MM-DD
Slot: <HLA | deep dive | scaling | backup>

## Context
<problem, forces; cite brief lines (brief.md:NN), assumption ids (A#), claim ids>

## Options considered
| Option | Pros | Cons | Cost | Lock-in |
|---|---|---|---|---|
| A | | | | |
| B | | | | |

## Decision
<what we do; simplest option that meets the stated requirements>

## Consequences
- Requirement served: <brief line / assumption>
- Cost: <estimate name from design/estimates.md>
- Risks and how they are contained:
- What would make us revisit:

## Three lenses
- PO: riders see availability that is at most 60 s old, or a clear stale marker.
- Eng: idempotent upserts keyed by station and report time; late reports ignored.
- CTO: one service and one Postgres, no new vendor.
