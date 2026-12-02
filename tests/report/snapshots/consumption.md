# Consumption

- Scale: `fixture`
- Machine: Fixture CPU, 8 cores, 16.0 GB RAM, FixtureOS, Python 3.11.9
- Versions: duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0

## SQL complexity

Counted by sqlglot on each answer file, parsed with the DuckDB dialect. Lines are counted after sqlglot pretty-prints the query without comments, so the author's style does not matter. One table per measure.

_Measured 2026-01-05T08:00:00+00:00._

### Joins

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| q01 | 3 | 1 | 1 |
| q02 | 4 | 2 | 2 |

### CTEs

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| q01 | 0 | 0 | 0 |
| q02 | 1 | 1 | 1 |

### Subqueries

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| q01 | 0 | 0 | 0 |
| q02 | 0 | 0 | 0 |

### Window functions

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| q01 | 0 | 0 | 0 |
| q02 | 1 | 1 | 1 |

### Distinct tables referenced

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| q01 | 4 | 2 | 2 |
| q02 | 5 | 3 | 3 |

### Lines after formatting

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| q01 | 22 | 14 | 14 |
| q02 | 26 | 18 | 18 |

![Joins per question](complexity_joins.png)

## Query time

Median milliseconds, with min to max in brackets. Each model runs in its own process on its own file only, after one warm-up run.

_Measured 2026-01-05T08:00:00+00:00; threads 4, memory_limit 4GB, warmup_runs 1, timed_runs 5._

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| q01 | 16.0 (15.0 to 17.5) | 12.0 (11.0 to 13.5) | 12.0 (11.0 to 13.5) |
| q02 | not timed (wrong answer) | 14.0 (13.0 to 15.5) | 14.0 (13.0 to 15.5) |

![Median query time per question](query_time.png)
