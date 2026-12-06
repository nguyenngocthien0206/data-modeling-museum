# Results: preliminary run at the medium scale

These are the numbers behind [`docs/findings.md`](../docs/findings.md). They come from one run at the `medium` scale, which the design treats as the check before the real benchmark at `large` (design 4.6). The large run has not been made yet. Read every number here as preliminary.

## What was run

| | |
|---|---|
| Scale | `medium`: 40 stores at the start, 6 opened, 3 closed, about 3.5 million order lines over 547 days |
| Machine | AMD Ryzen 7 7735HS, 16 logical cores, 27.3 GB RAM, Windows 11 (reported by Python as Windows-10-10.0.26300), Python 3.11.9 |
| Versions | duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0, matplotlib 3.11.2 |
| Code | the commit that adds this folder; the models are the frozen ones (`models-frozen` lock) |
| Query timing | each model in its own process, 4 threads, `memory_limit` 4 GB, one warm-up run, then the median of 5 timed runs |
| Dates | bench on 2026-12-05; challenges from 2026-12-05 18:30 to 2026-12-06 10:58 (UTC+7) |

Every JSON file follows [`schema.json`](schema.json) and carries the machine and versions it was measured with.

## Files

| File | Axis | What it holds |
|---|---|---|
| [`correctness.md`](correctness.md), `correctness.json` | Correctness | Every model layer against the reference answer, Q01 to Q10 |
| [`consumption.md`](consumption.md), `complexity.json`, `query_time.json` | Consumption | SQL complexity and query time per question and layer |
| [`production.md`](production.md), `build.json`, `storage.json`, `code_size.json` | Production | Full and daily build time, storage, code size |
| [`evolution.md`](evolution.md), `challenges/` | Evolution | The business change and extension challenges that were run |
| [`governance.md`](governance.md), `challenges/g1_erasure/` | Governance | The personal data erasure, on the models it was run on |
| [`hidden.md`](hidden.md), `hidden.json` | Consumption and evolution | The five hidden questions written after the freeze |
| `*.png` | | Joins per question, query time, build time, file size |

## How long it took

The time goes into measuring, not into the models.

- **Bench** (`museum all --scale medium`): about 4 hours.
  - Most of it is the build step. It replays seven daily loads per model and counts the rows changed after each one, by comparing the whole model file before and after.
  - The query timing step then failed on a DuckDB progress bar (fixed since), and `museum bench --only timing,hidden` finished it in 17.5 minutes.
- **Challenges** (`museum challenge run`): 5 to 50 minutes per challenge and model.
  - The solution itself takes 9 to 113 seconds.
  - The rest is copying the model file and counting the rows changed after each step with `EXCEPT ALL` in both directions on every table. Then every main question is checked against oracles recomputed on the extended data.
  - The longest runs were Data Vault on G1 and N1.1 (45 and 49 minutes), where its 2 GB file is compared after every step.

## What is missing

14 of the 23 challenge runs were made. The run was stopped there when the project was paused.

| Challenge | Run | Not run |
|---|---|---|
| N1.1 administrative merger | all four models | |
| N2.1 delivery partner | all four models | |
| N2.2 inventory | 3nf | kimball, data_vault, obt |
| N2.3 app events | | all four models |
| G1 erasure | 3nf, data_vault | kimball (its solution fails a dbt test, see below), obt (stopped with it) |
| Hidden H01 to H03 (OBT only) | obt | |

## Known problems in these numbers

- **G1 on 3nf: one wrong main answer.**
  - Q02 on the 3NF mart moves 1,671,000 VND of net revenue from GOLD to DIAMOND. The 3NF core is correct.
  - Cause: the solution's procedure is the ordinary daily load. That leaves the incremental `nf_fct_sales_line` pointing at customer versions that no longer exist after the erasure collapsed them.
  - The solution needs a full refresh of the mart fact. It is listed as wrong in [`governance.md`](governance.md).
- **G1 on kimball does not run.** After the erasure, the test `kimball_scd2_intervals_dim_customer_customer_id` finds one customer with a broken SCD2 interval, and the procedure stops.
- **Build "Seconds" equal wall seconds, and dbt nodes show 0.**
  - When the data folder is given as a relative path, dbt resolves `--target-path` against the project folder. It writes `run_results.json` and the manifest under `warehouse/data/...` instead of `data/<scale>/warehouse/.dbt/`. So the bench never finds dbt's own timings.
  - The build times are therefore wall times, including dbt start-up and parsing. That adds the same few seconds to every model.
  - The same cause leaves the code size page without compiled lines ("not compiled"). The storage page also shows every model as one layer.
- **One run only.** The min and max in brackets are the spread within one run. A second run, to see how much medians move between runs, has not been made.

## How to reproduce

```sh
uv sync
uv run museum all --scale medium   # generate, build, verify, bench, report
uv run museum challenge run --all --scale medium
uv run museum report --scale medium
```

`museum report` writes into `data/medium/results/`. This folder is a copy of that output, with the challenge results from `data/medium/challenges/` in `challenges/`. Expect about a day of machine time for the challenges, mostly for Data Vault.
