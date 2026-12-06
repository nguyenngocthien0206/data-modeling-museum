# Consumption

- Scale: `medium`
- Machine: AMD Ryzen 7 7735HS with Radeon Graphics, 16 cores, 27.3 GB RAM, Windows-10-10.0.26300-SP0, Python 3.11.9
- Versions: duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0, matplotlib 3.11.2, data-modeling-museum 0.1.0

## SQL complexity

Counted by sqlglot on each answer file, parsed with the DuckDB dialect. Lines are counted after sqlglot pretty-prints the query without comments, so the author's style does not matter. One table per measure.

_Measured 2026-12-05T10:24:03+00:00._

### Joins

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| q01 | 3 | 1 | 1 | 5 | 1 | 1 | 0 |
| q02 | 6 | 2 | 2 | 6 | 2 | 3 | 0 |
| q03 | 4 | 1 | 1 | 6 | 1 | 1 | 0 |
| q04 | 3 | 4 | 4 | 4 | 4 | 3 | 3 |
| q05 | 8 | 2 | 2 | 11 | 2 | 3 | 0 |
| q06 | 4 | 2 | 2 | 5 | 2 | 2 | 1 |
| q07 | 4 | 3 | 3 | 7 | 3 | 2 | 1 |
| q08 | 4 | 2 | 2 | 5 | 2 | 1 | 0 |
| q09 | 5 | 4 | 4 | 7 | 4 | 4 | 3 |
| q10 | 3 | 2 | 2 | 3 | 2 | 1 | 1 |

### CTEs

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| q01 | 2 | 0 | 0 | 5 | 0 | 1 | 0 |
| q02 | 4 | 0 | 0 | 8 | 0 | 2 | 0 |
| q03 | 3 | 0 | 0 | 5 | 0 | 3 | 1 |
| q04 | 5 | 5 | 5 | 6 | 5 | 5 | 5 |
| q05 | 5 | 0 | 0 | 9 | 0 | 2 | 0 |
| q06 | 2 | 2 | 2 | 5 | 2 | 2 | 2 |
| q07 | 4 | 2 | 2 | 8 | 2 | 3 | 2 |
| q08 | 3 | 1 | 1 | 6 | 1 | 2 | 1 |
| q09 | 5 | 3 | 3 | 9 | 3 | 4 | 4 |
| q10 | 2 | 2 | 2 | 3 | 2 | 2 | 2 |

### Subqueries

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| q01 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| q02 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| q03 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| q04 | 1 | 1 | 1 | 1 | 1 | 1 | 1 |
| q05 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| q06 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| q07 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| q08 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| q09 | 1 | 1 | 1 | 1 | 1 | 1 | 1 |
| q10 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

### Window functions

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| q01 | 0 | 0 | 0 | 3 | 0 | 0 | 0 |
| q02 | 0 | 0 | 0 | 5 | 0 | 0 | 0 |
| q03 | 0 | 0 | 0 | 3 | 0 | 0 | 0 |
| q04 | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| q05 | 0 | 0 | 0 | 6 | 0 | 0 | 0 |
| q06 | 1 | 1 | 1 | 4 | 1 | 0 | 0 |
| q07 | 0 | 0 | 0 | 4 | 0 | 0 | 0 |
| q08 | 1 | 1 | 1 | 4 | 1 | 1 | 1 |
| q09 | 0 | 0 | 0 | 4 | 0 | 0 | 0 |
| q10 | 1 | 1 | 1 | 2 | 1 | 1 | 1 |

### Distinct tables referenced

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| q01 | 4 | 2 | 2 | 6 | 2 | 2 | 1 |
| q02 | 5 | 2 | 2 | 6 | 2 | 3 | 1 |
| q03 | 4 | 2 | 2 | 6 | 2 | 2 | 1 |
| q04 | 1 | 2 | 2 | 2 | 2 | 1 | 1 |
| q05 | 7 | 2 | 2 | 11 | 2 | 3 | 1 |
| q06 | 4 | 2 | 2 | 5 | 2 | 2 | 1 |
| q07 | 5 | 3 | 3 | 8 | 3 | 3 | 2 |
| q08 | 5 | 3 | 3 | 6 | 3 | 2 | 1 |
| q09 | 4 | 3 | 3 | 6 | 3 | 3 | 1 |
| q10 | 3 | 2 | 2 | 3 | 2 | 1 | 1 |

### Lines after formatting

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| q01 | 35 | 12 | 12 | 59 | 12 | 25 | 10 |
| q02 | 62 | 23 | 23 | 92 | 23 | 44 | 19 |
| q03 | 52 | 23 | 23 | 70 | 23 | 43 | 31 |
| q04 | 53 | 55 | 55 | 63 | 55 | 53 | 53 |
| q05 | 78 | 27 | 27 | 119 | 27 | 50 | 23 |
| q06 | 53 | 47 | 47 | 83 | 47 | 49 | 46 |
| q07 | 56 | 34 | 34 | 88 | 34 | 44 | 30 |
| q08 | 47 | 25 | 25 | 70 | 25 | 35 | 21 |
| q09 | 70 | 50 | 50 | 103 | 50 | 62 | 54 |
| q10 | 35 | 33 | 33 | 43 | 33 | 31 | 31 |

![Joins per question](complexity_joins.png)

## Query time

Median milliseconds, with min to max in brackets. Each model runs in its own process on its own file only, after one warm-up run.

_Measured 2026-12-05T11:27:43+00:00; threads 4, memory_limit 4GB, warmup_runs 1, timed_runs 5._

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| q01 | 478.5 (436.3 to 523.3) | 109.3 (100.9 to 122.0) | 92.0 (89.5 to 116.6) | 3416.2 (2923.2 to 3660.7) | 112.4 (106.3 to 114.5) | 398.7 (378.2 to 447.6) | 107.1 (105.6 to 109.6) |
| q02 | 691.0 (680.7 to 692.6) | 244.4 (235.3 to 293.4) | 214.3 (209.7 to 235.8) | 4530.7 (4386.1 to 4768.8) | 243.1 (223.0 to 252.8) | 587.8 (568.9 to 658.3) | 217.9 (211.4 to 226.6) |
| q03 | 381.1 (371.6 to 402.5) | 259.2 (250.1 to 266.9) | 260.8 (256.0 to 267.5) | 3186.4 (3122.6 to 3281.6) | 260.7 (254.7 to 262.8) | 251.6 (246.8 to 278.0) | 222.6 (210.7 to 228.0) |
| q04 | 121.0 (115.1 to 127.9) | 102.4 (94.9 to 106.2) | 117.1 (115.1 to 121.3) | 1535.9 (1487.8 to 1576.1) | 116.5 (113.3 to 122.4) | 137.3 (135.6 to 152.5) | 102.9 (101.7 to 115.3) |
| q05 | 743.9 (699.2 to 803.0) | 392.2 (388.4 to 400.2) | 372.6 (361.9 to 382.5) | 5597.8 (5426.6 to 5809.5) | 462.9 (455.2 to 470.0) | 696.6 (681.3 to 741.3) | 315.7 (306.5 to 317.6) |
| q06 | 731.3 (712.2 to 759.0) | 384.4 (381.8 to 451.8) | 399.6 (375.8 to 403.0) | 3768.4 (3735.8 to 3854.1) | 394.1 (377.2 to 411.3) | 464.2 (452.3 to 465.9) | 430.9 (426.0 to 511.8) |
| q07 | 518.6 (515.3 to 538.3) | 148.5 (146.6 to 154.9) | 133.3 (129.2 to 137.5) | 4726.1 (4509.1 to 4769.3) | 205.8 (199.7 to 209.8) | 452.2 (443.9 to 456.7) | 126.6 (117.5 to 145.9) |
| q08 | 572.8 (553.3 to 590.3) | 178.6 (160.9 to 180.8) | 136.2 (127.4 to 171.3) | 4976.8 (4877.0 to 5221.3) | 164.2 (153.3 to 169.8) | 547.1 (533.7 to 559.2) | 238.7 (230.2 to 288.0) |
| q09 | 496.0 (492.9 to 504.4) | 108.5 (101.5 to 115.1) | 105.9 (95.2 to 109.5) | 4693.7 (4682.3 to 4791.1) | 116.5 (110.3 to 140.6) | 435.9 (422.0 to 455.1) | 128.2 (127.1 to 138.5) |
| q10 | 846.1 (820.3 to 861.2) | 498.7 (494.7 to 508.1) | 502.6 (479.9 to 514.0) | 2566.0 (2554.3 to 2594.3) | 539.0 (508.8 to 580.1) | 521.6 (518.2 to 546.2) | 467.4 (452.7 to 527.2) |

![Median query time per question](query_time.png)
