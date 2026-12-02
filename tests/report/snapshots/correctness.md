# Correctness

Each model's answer compared with the reference answer computed from the raw landing. A model that fails a question gets no query time for it.

- Scale: `fixture`
- Machine: Fixture CPU, 8 cores, 16.0 GB RAM, FixtureOS, Python 3.11.9
- Versions: duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| q01 | pass | pass | pass |
| q02 | FAIL | pass | pass |

- q02 3nf core: 2 rows differ, for example store_id=3: net_revenue 10 != 12
