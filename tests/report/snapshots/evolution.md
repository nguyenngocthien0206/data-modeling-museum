# Evolution

Each challenge changes the business or adds a source after the models were frozen. A model's solution is an overlay of files on the frozen repository, measured as a diff, then run on the extended data (design 10.1). One table per measure; an empty cell means the model has no solution for that challenge.

- Scale: `fixture`
- Machine: Fixture CPU, 8 cores, 16.0 GB RAM, FixtureOS, Python 3.11.9
- Versions: duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0

## Business changes

### Files added, changed, deleted

Files of the model's overlay, answer files included, against the frozen repository (with the challenge's shared change applied, if it has one).

| Challenge | 3nf | kimball |
|---|---|---|
| n1_change | 1, 1, 0 | 0, 2, 0 |

### dbt models touched

Models added or changed.

| Challenge | 3nf | kimball |
|---|---|---|
| n1_change | 2 | 2 |

### Lines added and removed

Changed lines of every file in the overlay, after normalising line endings.

| Challenge | 3nf | kimball |
|---|---|---|
| n1_change | +30 -0 | +14 -6 |

### Additive share

Lines added over all changed lines. 100% means the change only adds.

| Challenge | 3nf | kimball |
|---|---|---|
| n1_change | 100% | 70% |

### Procedure wall seconds

Every step of the solution's procedure, run on the extended data.

| Challenge | 3nf | kimball |
|---|---|---|
| n1_change | 20.9 | 12.3 |

### Rows changed by the procedure

Rows new or different in the model's file after the procedure.

| Challenge | 3nf | kimball |
|---|---|---|
| n1_change | 2,410 | 1,500 |

### Main answers

Main questions still correct after the change, and how many answer files the solution had to rewrite.

| Challenge | 3nf | kimball |
|---|---|---|
| n1_change | 2 of 2 correct, 1 rewritten | 2 of 2 correct |

## Extensions

### Files added, changed, deleted

Files of the model's overlay, answer files included, against the frozen repository (with the challenge's shared change applied, if it has one).

| Challenge | 3nf | kimball |
|---|---|---|
| n2_source | 4, 2, 0 | 3, 1, 0 |

### dbt models touched

Models added or changed.

| Challenge | 3nf | kimball |
|---|---|---|
| n2_source | 4 | 3 |

### Lines added and removed

Changed lines of every file in the overlay, after normalising line endings.

| Challenge | 3nf | kimball |
|---|---|---|
| n2_source | +120 -0 | +80 -2 |

### Additive share

Lines added over all changed lines. 100% means the change only adds.

| Challenge | 3nf | kimball |
|---|---|---|
| n2_source | 100% | 98% |

### Procedure wall seconds

Every step of the solution's procedure, run on the extended data.

| Challenge | 3nf | kimball |
|---|---|---|
| n2_source | 41.0 | 30.0 |

### Rows changed by the procedure

Rows new or different in the model's file after the procedure.

| Challenge | 3nf | kimball |
|---|---|---|
| n2_source | 26,000 | 20,000 |

### Main answers

Main questions still correct after the change, and how many answer files the solution had to rewrite.

| Challenge | 3nf | kimball |
|---|---|---|
| n2_source | 2 of 2 correct | 2 of 2 correct |

### New answers

The challenge's own questions, or the hidden questions it lets the model answer.

| Challenge | 3nf | kimball |
|---|---|---|
| n2_source | 1 of 2 correct | 1 of 1 correct |

### SQL complexity of the new answers

Joins / lines after formatting, counted as for the main questions.

| Question | 3nf core | 3nf mart | kimball |
|---|---|---|---|
| n2_source x01 | 6 / 70 | 2 / 31 | 2 / 30 |

### Daily load after the change

Median seconds of one daily run of the whole model, min to max in brackets.

| Challenge | 3nf | kimball |
|---|---|---|
| n2_source | 5.20 (5.10 to 5.30) | 4.20 (4.10 to 4.30) |

### Rows changed per day after the change

| Challenge | 3nf | kimball |
|---|---|---|
| n2_source | 702 | 502 |

### Size of the new tables

Compact size and rows of the tables the solution names as its own.

| Challenge | 3nf | kimball |
|---|---|---|
| n2_source | 5.0 MiB, 10,200 rows | 3.0 MiB, 9,000 rows |

- n2_source: a shared change every model needs alike, measured apart: 2 added and 0 changed files, +40 -0 lines.

## Changes for hidden questions

### Files added, changed, deleted

Files of the model's overlay, answer files included, against the frozen repository (with the challenge's shared change applied, if it has one).

| Challenge | 3nf | kimball |
|---|---|---|
| hidden_h01 | 2, 1, 0 |  |

### dbt models touched

Models added or changed.

| Challenge | 3nf | kimball |
|---|---|---|
| hidden_h01 | 1 |  |

### Lines added and removed

Changed lines of every file in the overlay, after normalising line endings.

| Challenge | 3nf | kimball |
|---|---|---|
| hidden_h01 | +51 -0 |  |

### Additive share

Lines added over all changed lines. 100% means the change only adds.

| Challenge | 3nf | kimball |
|---|---|---|
| hidden_h01 | 100% |  |

### Procedure wall seconds

Every step of the solution's procedure, run on the extended data.

| Challenge | 3nf | kimball |
|---|---|---|
| hidden_h01 | 33.3 |  |

### Rows changed by the procedure

Rows new or different in the model's file after the procedure.

| Challenge | 3nf | kimball |
|---|---|---|
| hidden_h01 | 179,026 |  |

### Main answers

Main questions still correct after the change, and how many answer files the solution had to rewrite.

| Challenge | 3nf | kimball |
|---|---|---|
| hidden_h01 | 2 of 2 correct |  |

### New answers

The challenge's own questions, or the hidden questions it lets the model answer.

| Challenge | 3nf | kimball |
|---|---|---|
| hidden_h01 | 1 of 1 correct |  |

### SQL complexity of the new answers

Joins / lines after formatting, counted as for the main questions.

| Question | 3nf mart |
|---|---|
| hidden_h01 h01 | 0 / 22 |

## Wrong answers

- n2_source 3nf, x01 mart: 2 rows missing
