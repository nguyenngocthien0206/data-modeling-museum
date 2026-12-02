# ADR-0003: An in-repo Data Vault macro library

Status: accepted, 2026-12-02

## Context

Data Vault 2.0 is meant to be generated: hubs, links and satellites follow a handful of patterns, and teams use a macro package to stamp them out (DV2 Ch. 3). The two established dbt packages were checked:

- **automate_dv** (formerly dbtvault) targets the large cloud warehouses (Snowflake, BigQuery and others). DuckDB is not among its supported platforms.
- **datavault4dbt** covers a similar list of warehouses. DuckDB is not supported either.

Both dispatch every macro by adapter. DuckDB's SQL is close to Postgres, so a shim that routes `duckdb__` calls to another adapter's implementations looked possible.

Platform support moves; it should be checked again whenever dbt is upgraded, and corrections are welcome.

## Decision

Write a small macro library in `warehouse/macros/data_vault/`:

- `dv_hash`, `dv_hash_diff`: one documented hashing recipe (cast to text, trim, upper case for keys, `-1` for null or empty, `||` delimiter, MD5, upper-case hex).
- `dv_hub`, `dv_link`, `dv_sat`, `dv_eff_sat`: insert-only structures. Each reads the staged versions landed after the newest load date already in the table, so one code path loads several versions of a key in one batch (the first load) and a single day (every later load). A satellite inserts a row only when its hash diff changes, comparing against the previous version in the batch or the newest stored row. The effectivity satellite inserts two rows when a driving key moves: the new relationship active, the old one inactive.
- `dv_pit`: a point-in-time table per hub (see below).
- Generic tests `dv_unique_key` and `dv_valid_intervals`.

Every raw vault model is one macro call. The library's lines count as framework code, apart from the model's own code (design 9.5).

## Alternatives considered

- **A dispatch shim over another adapter's implementations.** Rejected. The packages rely on adapter-specific details (temporary tables, merge and window behavior, type casts and hashing functions), so a shim would need patches inside a third-party package. Every package upgrade could break it silently, and readers would have to understand two packages to trust one number.
- **Hand-written raw vault models.** Rejected: it contradicts DV20 (structures are generated) and would overstate the Data Vault's hand-written code.
- **Wait for DuckDB support upstream.** Not available when the model was built; revisit when upgrading dbt (design 15.3).

## Scope limits

- **Supported:** hubs fed by several sources, links with dependent child keys, satellites with change detection by hash diff, effectivity satellites on driving-key links, ghost records, and PITs.
- **Not supported:** multi-active satellites, record-tracking or status-tracking satellites, same-as links, hierarchical links, and transactional (non-historized) links. None is needed by the base requirements. A challenge that needs one adds it to the library in its own PR, and the added lines are counted.
- **PIT shape.** The PIT has one row per hub key per load date on which one of its satellites changed. It does not have a row per key per calendar day. A full daily grid would hold about 219 million rows for customers alone at the large scale. Look-ups between change days take the latest snapshot at or before the date wanted. This is recorded as a deviation on DV21.
