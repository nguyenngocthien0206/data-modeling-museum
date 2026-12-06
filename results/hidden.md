# Hidden questions

Five questions written after the models were frozen (design 12.5). Each layer either answers from the frozen model (pass or FAIL against the reference) or needs a change, measured as a hidden challenge: its diff, procedure and correctness are in that challenge's results.

- Scale: `medium`
- Machine: AMD Ryzen 7 7735HS with Radeon Graphics, 16 cores, 27.3 GB RAM, Windows-10-10.0.26300-SP0, Python 3.11.9
- Versions: duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0, matplotlib 3.11.2, data-modeling-museum 0.1.0

_Measured 2026-12-05T11:30:49+00:00._

## Answerable without a change

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| h01 | pass | pass | pass | pass | pass | change: hidden_h01 | change: hidden_h01 |
| h02 | pass | pass | pass | pass | pass | pass | change: hidden_h02 |
| h03 | pass | pass | pass | pass | pass | pass | change: hidden_h03 |
| h04 | pass | pass | pass | pass | pass | pass | pass |
| h05 | pass | pass | pass | pass | pass | pass | pass |

## SQL complexity

Counted as for the main questions. Where a layer needed a change, the count is of the answer written after it.

### Joins

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| h01 | 4 | 2 | 2 | 6 | 2 | 2 (after the change) | 0 (after the change) |
| h02 | 11 | 7 | 7 | 13 | 7 | 6 | 4 (after the change) |
| h03 | 4 | 2 | 2 | 7 | 2 | 1 | 1 (after the change) |
| h04 | 3 | 2 | 2 | 5 | 2 | 2 | 2 |
| h05 | 0 | 0 | 0 | 2 | 0 | 0 | 0 |

### CTEs

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| h01 | 2 | 1 | 1 | 6 | 1 | 1 (after the change) | 1 (after the change) |
| h02 | 5 | 4 | 4 | 10 | 4 | 5 | 5 (after the change) |
| h03 | 3 | 2 | 2 | 6 | 2 | 2 | 2 (after the change) |
| h04 | 2 | 2 | 2 | 4 | 2 | 2 | 2 |
| h05 | 2 | 3 | 3 | 3 | 3 | 3 | 2 |

### Subqueries

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| h01 | 0 | 0 | 0 | 0 | 0 | 0 (after the change) | 0 (after the change) |
| h02 | 0 | 0 | 0 | 0 | 0 | 0 | 0 (after the change) |
| h03 | 0 | 0 | 0 | 0 | 0 | 0 | 0 (after the change) |
| h04 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| h05 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

### Window functions

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| h01 | 1 | 2 | 2 | 5 | 2 | 1 (after the change) | 2 (after the change) |
| h02 | 0 | 0 | 0 | 6 | 0 | 0 | 0 (after the change) |
| h03 | 0 | 0 | 0 | 3 | 0 | 0 | 0 (after the change) |
| h04 | 0 | 0 | 0 | 2 | 0 | 0 | 0 |
| h05 | 2 | 2 | 2 | 3 | 2 | 2 | 2 |

### Distinct tables referenced

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| h01 | 5 | 3 | 3 | 7 | 3 | 3 (after the change) | 1 (after the change) |
| h02 | 8 | 4 | 4 | 10 | 4 | 3 | 2 (after the change) |
| h03 | 5 | 3 | 3 | 8 | 3 | 2 | 2 (after the change) |
| h04 | 3 | 2 | 2 | 5 | 2 | 2 | 2 |
| h05 | 1 | 1 | 1 | 3 | 1 | 1 | 1 |

### Lines after formatting

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| h01 | 38 | 25 | 25 | 70 | 25 | 25 (after the change) | 22 (after the change) |
| h02 | 82 | 66 | 66 | 127 | 66 | 74 | 67 (after the change) |
| h03 | 49 | 39 | 39 | 83 | 39 | 37 | 37 (after the change) |
| h04 | 46 | 42 | 42 | 64 | 42 | 42 | 42 |
| h05 | 29 | 35 | 35 | 41 | 35 | 35 | 29 |
