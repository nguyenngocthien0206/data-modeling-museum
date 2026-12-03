# Production

- Scale: `fixture`
- Machine: Fixture CPU, 8 cores, 16.0 GB RAM, FixtureOS, Python 3.11.9
- Versions: duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0

## Build

`dbt run`, without tests. Seconds are dbt's own elapsed time; wall seconds add Python start-up and dbt parsing.

_Measured 2026-01-05T08:00:00+00:00; incremental_days 3._

### Full build

| Model | Seconds | Wall seconds | dbt nodes |
|---|---|---|---|
| staging | 2.40 | 10.00 | 30 |
| 3nf | 9.80 | 18.10 | 24 |
| kimball | 6.30 | 14.70 | 11 |

### Daily incremental

A full build up to a few days before the last extract, then one run per day. Rows changed are rows new or different after the day's run, over every table.

| Model | Days | Median seconds | Min | Max | Median rows changed |
|---|---|---|---|---|---|
| 3nf | 3 | 2.10 | 2.00 | 2.50 | 510 |
| kimball | 3 | 1.20 | 1.00 | 1.40 | 510 |

![Full build and daily incremental time](build_time.png)

## Storage

One DuckDB file per model holds all its layers. The size is that of a compact copy (every table copied into a new file), so it does not depend on how many times the model was rebuilt. The raw file and its free blocks, left behind by earlier builds, are shown apart for fragmentation.

_Measured 2026-01-05T08:00:00+00:00._

### File size

| Model | MiB (compact) | Raw file MiB | Free blocks |
|---|---|---|---|
| 3nf | 39.1 | 61.0 | 96 of 336 |
| kimball | 24.3 | 40.1 | 59 of 153 |

### Tables and rows per layer

| Model | Layer | Tables | Rows |
|---|---|---|---|
| 3nf | core | 15 | 400,000 |
| 3nf | mart | 11 | 226,988 |
| kimball | (one layer) | 11 | 226,988 |

![File size per model](storage.png)

## Code size

Hand-written lines are non-blank, non-comment lines and approximate authoring effort. Framework lines are shared macro libraries for a model family. Compiled lines are what dbt actually runs, and what someone reads when debugging.

_Measured 2026-01-05T08:00:00+00:00._

| Model | dbt models | Files | SQL lines | YAML lines | Macro lines | Framework lines | Compiled lines |
|---|---|---|---|---|---|---|---|
| 3nf | 24 | 30 | 700 | 260 | 0 | 0 | not compiled |
| kimball | 11 | 15 | 412 | 147 | 64 | 0 | 574 |
