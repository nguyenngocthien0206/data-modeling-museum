# Governance

A governance challenge asks each model to erase personal data, history included. The model is scanned for the personal values before the procedure and after each step: every text column of every table, so the check is automatic and the same for every model (design 10.3).

- Scale: `medium`
- Machine: AMD Ryzen 7 7735HS with Radeon Graphics, 16 cores, 27.3 GB RAM, Windows-10-10.0.26300-SP0, Python 3.11.9
- Versions: duckdb 2.0.1, dbt-core 1.12.7, dbt-duckdb 1.11.1, sqlglot 30.35.0, matplotlib 3.11.2, data-modeling-museum 0.1.0

## g1_erasure

39 personal values to erase; 54 more are shared with people who did not ask and are left out of the scan.

### Erasure

Cells are rows times columns holding a personal value. The landing purge rewrites the archived extracts, timed apart.

| Model | Tables holding personal data | Cells before | Steps | Procedure wall seconds | Rows changed | Rows removed | Cells left after | Landing purge seconds | Main answers |
|---|---|---|---|---|---|---|---|---|---|
| 3nf | 2 | 144 | 1 | 20.2 | 105 | 107 | none | 3.0 | 19 of 20 correct |
| data_vault | 2 | 170 | 3 | 58.6 | 167 | 107 | none | 3.6 | 20 of 20 correct |

### Steps

| Model | Step | Kind | Wall seconds | Rows changed | Rows removed | Cells left after |
|---|---|---|---|---|---|---|
| 3nf | the ordinary daily load, which rebuilds each member's history from the purged landing | dbt | 20.2 | 105 | 107 | 0 |
| data_vault | the ordinary daily load, which adds the blanked version of each member | dbt | 39.2 | 80 | 20 | 170 |
| data_vault | blank the older rows of the personal data satellite | dbt | 9.2 | 33 | 33 | 105 |
| data_vault | rebuild the customer dimension of the information mart | dbt | 10.3 | 54 | 54 | 0 |

### Change to the model

| Model | Files added, changed, deleted | Lines added and removed | Additive share |
|---|---|---|---|
| 3nf | 0, 0, 0 | +0 -0 |  |
| data_vault | 1, 0, 0 | +38 -0 | 100% |

The landing purge rewrote 41 files and blanked 54 rows.

## Wrong answers

- g1_erasure 3nf, q02 mart: {'perspective': 'at_order', 'tier_code': 'DIAMOND'}: net_revenue is 7770280000, expected 7768609000; {'perspective': 'at_order', 'tier_code': 'GOLD'}: net_revenue is 20168175000, expected 20169846000
