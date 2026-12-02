# ADR-0001: Build SCD2 from staged versions, not from dbt snapshots

Status: accepted, 2026-12-02

## Context

The source overwrites customers, products, stores and employees in place. History only exists in the sequence of daily extracts, which staging exposes as `stg_<table>__versions` (every landed version, with `updated_at` and `_load_date`).

dbt's built-in answer to slowly changing dimensions is the snapshot: on each run it compares the current source rows with the snapshot table and closes or opens rows. That works when the snapshot is the only place history is kept, but here it has three problems:

- A snapshot only records history when it runs. Building two years of history means replaying `dbt snapshot` once per day, 547 times, before the first query.
- A snapshot cannot be fully refreshed: dropping it loses the history for good. That clashes with the immutable landing (ADR-0002), where any model must be rebuildable and its rebuild cost measured.
- One snapshot run sees one row per key. If several versions of a key land at once (a backfill, a late batch), all but the last are lost.

## Decision

Type 2 dimensions are built by a small macro, `kimball_scd2`, over the staged versions:

- Each version whose tracked (type 2) attributes differ from the previous version opens a row; versions that only change type 1 attributes are collapsed, and the type 1 values are taken from the latest version for every row.
- `valid_from` is the version's `updated_at` (the business time of the change), except for a key's first row, which is valid from the beginning of time because nothing earlier is known; `valid_to` is the next row's `valid_from`, and `is_current` marks the open row. Facts find their version with a point-in-time (ASOF) join on the event time, so late-arriving facts still get the version in effect when they happened.
- The models are incremental: only keys with a version landed after the newest one already loaded are recomputed (all their versions, delete and insert). Each row stores the newest load date of its key, including collapsed type 1 versions, so the watermark never skips a change.

## Alternatives considered

- **dbt snapshots with a day-by-day replay.** Faithful to common dbt practice, but full builds become 547 sequential runs and a lost snapshot cannot be rebuilt.
- **Snapshots on top of the versions view.** Still one row per key per run, so batches with several versions lose history.

## Consequences

- Full refresh and incremental runs produce identical tables (tested), so rebuild cost is a real, measurable number.
- The Kimball model owns a macro instead of using a dbt built-in; its lines count toward the model's hand-written code.
- Surrogate keys must be stable across full and incremental runs without a key-map table, so they are derived from the natural key and the version number (recorded as a deviation in the Kimball checklist).
