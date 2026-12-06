# Evolution

Each challenge changes the business or adds a source after the models were frozen. A model's solution is an overlay of files on the frozen repository, measured as a diff, then run on the extended data (design 10.1). One table per measure; an empty cell means the model has no solution for that challenge.

- Scale: `medium`
- Machine: AMD Ryzen 7 7735HS with Radeon Graphics, 16 cores, 27.3 GB RAM, Windows-10-10.0.26300-SP0, Python 3.11.9
- Versions: duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0, matplotlib 3.11.2, data-modeling-museum 0.1.0

## Business changes

### Files added, changed, deleted

Files of the model's overlay, answer files included, against the frozen repository (with the challenge's shared change applied, if it has one).

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n1_1_admin_merger | 1, 4, 0 | 0, 3, 0 | 3, 3, 0 | 1, 5, 0 |

### dbt models touched

Models added or changed.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n1_1_admin_merger | 4 | 2 | 5 | 4 |

### Lines added and removed

Changed lines of every file in the overlay, after normalising line endings.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n1_1_admin_merger | +59 -5 | +53 -4 | +113 -8 | +73 -12 |

### Additive share

Lines added over all changed lines. 100% means the change only adds.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n1_1_admin_merger | 92% | 93% | 93% | 86% |

### Procedure wall seconds

Every step of the solution's procedure, run on the extended data.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n1_1_admin_merger | 35.3 | 43.7 | 112.8 | 103.2 |

### Rows changed by the procedure

Rows new or different in the model's file after the procedure.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n1_1_admin_merger | 2,048,814 | 817,242 | 4,858,226 | 5,036,738 |

### Main answers

Main questions still correct after the change, and how many answer files the solution had to rewrite.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n1_1_admin_merger | 18 of 18 correct | 9 of 9 correct | 18 of 18 correct | 18 of 18 correct |

### New answers

The challenge's own questions, or the hidden questions it lets the model answer.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n1_1_admin_merger | 6 of 6 correct | 3 of 3 correct | 6 of 6 correct | 6 of 6 correct |

### SQL complexity of the new answers

Joins / lines after formatting, counted as for the main questions.

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| n1_1_admin_merger c01 | 11 / 70 | 1 / 12 | 1 / 12 | 15 / 134 | 1 / 12 | 2 / 25 | 0 / 10 |
| n1_1_admin_merger c02 | 11 / 70 | 1 / 12 | 1 / 12 | 15 / 134 | 1 / 12 | 2 / 25 | 0 / 10 |
| n1_1_admin_merger c03 | 6 / 57 | 1 / 13 | 1 / 13 | 10 / 99 | 1 / 13 | 2 / 29 | 0 / 11 |

- n1_1_admin_merger: a shared change every model needs alike, measured apart: 2 added and 3 changed files, +37 -4 lines.

## Extensions

### Files added, changed, deleted

Files of the model's overlay, answer files included, against the frozen repository (with the challenge's shared change applied, if it has one).

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n2_1_delivery_partner | 5, 3, 0 | 2, 2, 0 | 10, 4, 0 | 2, 10, 0 |
| n2_2_inventory | 9, 2, 0 |  |  |  |

### dbt models touched

Models added or changed.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n2_1_delivery_partner | 6 | 3 | 11 | 4 |
| n2_2_inventory | 9 |  |  |  |

### Lines added and removed

Changed lines of every file in the overlay, after normalising line endings.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n2_1_delivery_partner | +229 -0 | +86 -1 | +241 -1 | +163 -22 |
| n2_2_inventory | +398 -0 |  |  |  |

### Additive share

Lines added over all changed lines. 100% means the change only adds.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n2_1_delivery_partner | 100% | 99% | 100% | 88% |
| n2_2_inventory | 100% |  |  |  |

### Procedure wall seconds

Every step of the solution's procedure, run on the extended data.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n2_1_delivery_partner | 45.3 | 49.5 | 96.2 | 93.7 |
| n2_2_inventory | 45.2 |  |  |  |

### Rows changed by the procedure

Rows new or different in the model's file after the procedure.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n2_1_delivery_partner | 2,123,784 | 792,882 | 5,032,999 | 5,103,519 |
| n2_2_inventory | 3,847,379 |  |  |  |

### Main answers

Main questions still correct after the change, and how many answer files the solution had to rewrite.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n2_1_delivery_partner | 20 of 20 correct | 10 of 10 correct | 20 of 20 correct | 20 of 20 correct, 6 rewritten |
| n2_2_inventory | 20 of 20 correct |  |  |  |

### New answers

The challenge's own questions, or the hidden questions it lets the model answer.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| n2_1_delivery_partner | 6 of 6 correct | 3 of 3 correct | 6 of 6 correct | 6 of 6 correct |
| n2_2_inventory | 6 of 6 correct |  |  |  |

### SQL complexity of the new answers

Joins / lines after formatting, counted as for the main questions.

| Question | 3nf core | 3nf mart | kimball | data_vault core | data_vault mart | obt core | obt mart |
|---|---|---|---|---|---|---|---|
| n2_1_delivery_partner d01 | 4 / 60 | 2 / 28 | 2 / 28 | 7 / 112 | 2 / 28 | 1 / 47 | 0 / 10 |
| n2_1_delivery_partner d02 | 5 / 74 | 1 / 43 | 1 / 43 | 13 / 144 | 1 / 43 | 2 / 67 | 0 / 16 |
| n2_1_delivery_partner d03 | 1 / 12 | 0 / 8 | 0 / 8 | 1 / 8 | 0 / 8 | 0 / 8 | 0 / 8 |
| n2_2_inventory i01 | 20 / 211 | 5 / 42 |  |  |  |  |  |
| n2_2_inventory i02 | 13 / 155 | 1 / 41 |  |  |  |  |  |
| n2_2_inventory i03 | 22 / 261 | 3 / 41 |  |  |  |  |  |

- n2_1_delivery_partner: a shared change every model needs alike, measured apart: 6 added and 2 changed files, +79 -0 lines.
- n2_2_inventory: a shared change every model needs alike, measured apart: 10 added and 2 changed files, +128 -0 lines.

## Changes for hidden questions

### Files added, changed, deleted

Files of the model's overlay, answer files included, against the frozen repository (with the challenge's shared change applied, if it has one).

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| hidden_h01 |  |  |  | 2, 3, 0 |
| hidden_h02 |  |  |  | 2, 1, 0 |
| hidden_h03 |  |  |  | 2, 1, 0 |

### dbt models touched

Models added or changed.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| hidden_h01 |  |  |  | 2 |
| hidden_h02 |  |  |  | 1 |
| hidden_h03 |  |  |  | 1 |

### Lines added and removed

Changed lines of every file in the overlay, after normalising line endings.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| hidden_h01 |  |  |  | +51 -0 |
| hidden_h02 |  |  |  | +119 -0 |
| hidden_h03 |  |  |  | +70 -0 |

### Additive share

Lines added over all changed lines. 100% means the change only adds.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| hidden_h01 |  |  |  | 100% |
| hidden_h02 |  |  |  | 100% |
| hidden_h03 |  |  |  | 100% |

### Procedure wall seconds

Every step of the solution's procedure, run on the extended data.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| hidden_h01 |  |  |  | 35.5 |
| hidden_h02 |  |  |  | 8.5 |
| hidden_h03 |  |  |  | 8.7 |

### Rows changed by the procedure

Rows new or different in the model's file after the procedure.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| hidden_h01 |  |  |  | 3,459,262 |
| hidden_h02 |  |  |  | 642 |
| hidden_h03 |  |  |  | 88,601 |

### Main answers

Main questions still correct after the change, and how many answer files the solution had to rewrite.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| hidden_h01 |  |  |  | 20 of 20 correct |
| hidden_h02 |  |  |  | 20 of 20 correct |
| hidden_h03 |  |  |  | 20 of 20 correct |

### New answers

The challenge's own questions, or the hidden questions it lets the model answer.

| Challenge | 3nf | kimball | data_vault | obt |
|---|---|---|---|---|
| hidden_h01 |  |  |  | 2 of 2 correct |
| hidden_h02 |  |  |  | 2 of 2 correct |
| hidden_h03 |  |  |  | 2 of 2 correct |

### SQL complexity of the new answers

Joins / lines after formatting, counted as for the main questions.

| Question | obt core | obt mart |
|---|---|---|
| hidden_h01 h01 | 2 / 25 | 0 / 22 |
| hidden_h02 h02 | 6 / 74 | 4 / 67 |
| hidden_h03 h03 | 1 / 37 | 1 / 37 |
