# Hidden questions

Five questions written after the models were frozen (design 12.5). Each layer either answers from the frozen model (pass or FAIL against the reference) or needs a change, measured as a hidden challenge: its diff, procedure and correctness are in that challenge's results.

- Scale: `fixture`
- Machine: Fixture CPU, 8 cores, 16.0 GB RAM, FixtureOS, Python 3.11.9
- Versions: duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0

_Measured 2026-01-05T08:00:00+00:00._

## Answerable without a change

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| h01 | pass | change: hidden_h01 | pass |
| h02 | pass | no answer | FAIL |

## SQL complexity

Counted as for the main questions. Where a layer needed a change, the count is of the answer written after it.

### Joins

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| h01 | 4 | 3 (after the change) | 2 |
| h02 | 6 |  | 1 |

### CTEs

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| h01 | 1 | 1 (after the change) | 1 |
| h02 | 1 |  | 1 |

### Subqueries

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| h01 | 0 | 0 (after the change) | 0 |
| h02 | 0 |  | 0 |

### Window functions

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| h01 | 0 | 0 (after the change) | 0 |
| h02 | 0 |  | 0 |

### Distinct tables referenced

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| h01 | 5 | 4 (after the change) | 3 |
| h02 | 7 |  | 2 |

### Lines after formatting

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| h01 | 14 | 13 (after the change) | 12 |
| h02 | 16 |  | 11 |

- h02 kimball: missing row {'quarter_end': '2024-03-31'}
