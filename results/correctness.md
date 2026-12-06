# Correctness

Each model's answer compared with the reference answer computed from the raw landing. A model that fails a question gets no query time for it.

- Scale: `medium`
- Machine: AMD Ryzen 7 7735HS with Radeon Graphics, 16 cores, 27.3 GB RAM, Windows-10-10.0.26300-SP0, Python 3.11.9
- Versions: duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0, matplotlib 3.11.2, data-modeling-museum 0.1.0

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| q01 | pass | pass | pass | pass | pass | pass | pass |
| q02 | pass | pass | pass | pass | pass | pass | pass |
| q03 | pass | pass | pass | pass | pass | pass | pass |
| q04 | pass | pass | pass | pass | pass | pass | pass |
| q05 | pass | pass | pass | pass | pass | pass | pass |
| q06 | pass | pass | pass | pass | pass | pass | pass |
| q07 | pass | pass | pass | pass | pass | pass | pass |
| q08 | pass | pass | pass | pass | pass | pass | pass |
| q09 | pass | pass | pass | pass | pass | pass | pass |
| q10 | pass | pass | pass | pass | pass | pass | pass |
