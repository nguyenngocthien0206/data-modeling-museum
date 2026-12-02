# ADR-0006: EDW entities, history tables and warehouse keys

Status: accepted, 2026-12-02

## Context

The 3NF core has to be normalized, time-variant and nonvolatile (Inmon), while the source overwrites customers, products, stores and employees in place. Three questions had to be settled before writing any model:

- Where history lives: on the entity row itself (a new entity row per change), or beside it.
- How a history record is dated, given that a version reaches the warehouse one or more days after it happened.
- How warehouse keys are made, given that a full refresh and a daily incremental run must give the same keys.

## Decision

- **Entities hold what does not change; history tables hold what does.** `customer`, `product`, `store` and `employee` keep one row per business key with the attributes that do not change in the base data. Each changing group of attributes gets its own effective-dated table: tier and address of a member, list price of a product, lifecycle of a store, assignment of an employee. A record opens only when one of its own attributes changes, so a tier change does not create an address record.
- **Business time, not load time.** A record is effective from the `updated_at` of the version that changed it, until the next record starts. `load_date` is kept next to it for lineage. The first record starts at the first version's `updated_at`: the EDW does not claim knowledge it does not have. (The mart, being a Kimball-style star, opens its first dimension version at the beginning of time, as the Kimball checklist does.)
- **Transactions keep every version.** Orders, lines, order promotions and shifts are stored once per landed version with `is_current` and `superseded_at`; nothing is updated in place except those two flags, which are recomputed for the keys that changed.
- **Hashed warehouse keys.** A warehouse key is 63 bits of the MD5 of the entity name and the source key. It is independent of the source key's type and format, needs no key-map table, and is the same on every run. Source keys stay on the entity rows for lineage.

## Alternatives considered

- **One versioned row per entity (SCD2 inside the EDW).** Simpler to query, but it is the dimensional answer, and it mixes independent change rates: every address move would copy the tier, and every tier change would copy the address.
- **Sequential warehouse keys with a key-map table.** Closer to classic Inmon practice. Deterministic numbering across incremental runs needs an ordering rule (first load date, then source key) and a lookup on every load; the hash gives the same guarantees with less code. Collisions at 63 bits are negligible at these volumes.
- **History dated by load date.** Easier to reason about for audits, but late-arriving versions would then be effective after sales they actually preceded, and as-was answers would be wrong for those days.

## Consequences

- Every as-was question on the core joins a history table on an interval (`ordered_at >= eff_from and ordered_at < eff_to`), and a member's dimension version in the mart has to merge two timelines (tier and address). That extra work is the measured cost of a normalized, nonvolatile core.
- Order totals, allocated discounts and shift hours are not stored in the EDW (derived data belongs in marts), so every core answer recomputes order net from lines and order promotions.
- Hash keys make the EDW resemble Data Vault on one point. The difference that matters stays: entities and relationships are modeled by meaning (an order references its store and customer directly), not as hubs, links and satellites.
