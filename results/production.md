# Production

- Scale: `medium`
- Machine: AMD Ryzen 7 7735HS with Radeon Graphics, 16 cores, 27.3 GB RAM, Windows-10-10.0.26300-SP0, Python 3.11.9
- Versions: duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0, matplotlib 3.11.2, data-modeling-museum 0.1.0

## Build

`dbt run`, without tests. Seconds are dbt's own elapsed time; wall seconds add Python start-up and dbt parsing.

_Measured 2026-12-05T10:18:59+00:00; incremental_days 7._

### Full build

| Model | Seconds | Wall seconds | dbt nodes |
|---|---|---|---|
| staging | 16.98 | 16.98 | 0 |
| 3nf | 51.83 | 51.83 | 0 |
| kimball | 39.89 | 39.89 | 0 |
| data_vault | 286.37 | 286.37 | 0 |
| obt | 64.37 | 64.37 | 0 |

### Daily incremental

A full build up to a few days before the last extract, then one run per day. Rows changed are rows new or different after the day's run, over every table.

| Model | Days | Median seconds | Min | Max | Median rows changed |
|---|---|---|---|---|---|
| 3nf | 7 | 17.99 | 17.42 | 19.95 | 21,432 |
| kimball | 7 | 19.59 | 17.06 | 22.48 | 8,512 |
| data_vault | 7 | 30.34 | 27.74 | 34.53 | 51,613 |
| obt | 7 | 21.73 | 19.64 | 22.58 | 17,586 |

![Full build and daily incremental time](build_time.png)

## Storage

One DuckDB file per model holds all its layers. The size is that of a compact copy (every table copied into a new file), so it does not depend on how many times the model was rebuilt. The raw file and its free blocks, left behind by earlier builds, are shown apart for fragmentation.

_Measured 2026-12-05T10:24:02+00:00._

### File size

| Model | MiB (compact) | Raw file MiB | Free blocks |
|---|---|---|---|
| 3nf | 367.3 | 801.0 | 1,656 of 3,204 |
| kimball | 112.5 | 273.0 | 630 of 1,092 |
| data_vault | 944.5 | 2,154.8 | 4,765 of 8,619 |
| obt | 259.8 | 494.0 | 890 of 1,976 |

### Tables and rows per layer

| Model | Layer | Tables | Rows |
|---|---|---|---|
| 3nf | (one layer) | 30 | 10,438,784 |
| kimball | (one layer) | 11 | 4,057,233 |
| data_vault | (one layer) | 48 | 25,761,252 |
| obt | (one layer) | 9 | 7,582,025 |

![File size per model](storage.png)

## Code size

Hand-written lines are non-blank, non-comment lines and approximate authoring effort. Framework lines are shared macro libraries for a model family. Compiled lines are what dbt actually runs, and what someone reads when debugging.

_Measured 2026-12-05T10:24:02+00:00._

| Model | dbt models | Files | SQL lines | YAML lines | Macro lines | Framework lines | Compiled lines |
|---|---|---|---|---|---|---|---|
| 3nf | 30 | 35 | 704 | 266 | 66 | 0 | not compiled |
| kimball | 11 | 15 | 412 | 147 | 64 | 0 | not compiled |
| data_vault | 48 | 54 | 567 | 492 | 0 | 258 | not compiled |
| obt | 9 | 13 | 349 | 174 | 45 | 0 | not compiled |
