# Governance

A governance challenge asks each model to erase personal data, history included. The model is scanned for the personal values before the procedure and after each step: every text column of every table, so the check is automatic and the same for every model (design 10.3).

- Scale: `fixture`
- Machine: Fixture CPU, 8 cores, 16.0 GB RAM, FixtureOS, Python 3.11.9
- Versions: duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0

## g1_erasure

120 personal values to erase; 4 more are shared with people who did not ask and are left out of the scan.

### Erasure

Cells are rows times columns holding a personal value. The landing purge rewrites the archived extracts, timed apart.

| Model | Tables holding personal data | Cells before | Steps | Procedure wall seconds | Rows changed | Rows removed | Cells left after | Landing purge seconds | Main answers |
|---|---|---|---|---|---|---|---|---|---|
| 3nf | 2 | 140 | 2 | 10.2 | 140 | 5 | none | 2.6 | 2 of 2 correct |
| kimball | 1 | 80 | 1 | 6.0 | 40 | 0 | none | 2.5 | 2 of 2 correct |

### Steps

| Model | Step | Kind | Wall seconds | Rows changed | Rows removed | Cells left after |
|---|---|---|---|---|---|---|
| 3nf | rebuild | dbt | 9.0 | 80 | 0 | 60 |
| 3nf | scrub history | sql | 1.2 | 60 | 5 | 0 |
| kimball | rebuild members | dbt | 6.0 | 40 | 0 | 0 |

### Change to the model

| Model | Files added, changed, deleted | Lines added and removed | Additive share |
|---|---|---|---|
| 3nf | 2, 1, 0 | +60 -0 | 100% |
| kimball | 1, 1, 0 | +25 -3 | 89% |

The landing purge rewrote 547 files and blanked 3,100 rows.
