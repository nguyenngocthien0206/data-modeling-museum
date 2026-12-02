# 3NF (Inmon CIF) review checklist

Sources:

- W. H. Inmon, *Building the Data Warehouse*, 4th ed., Wiley, 2005 (abbreviated "BtDW").
- W. H. Inmon, Claudia Imhoff and Ryan Sousa, *Corporate Information Factory*, 2nd ed., Wiley, 2001 (abbreviated "CIF").

Rows cite chapters where checked; otherwise the topic.

See [README.md](README.md) for how statuses work.

## The four defining properties

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| N01 | Subject-oriented: the EDW is organized around major subjects (customer, product, store, sales, workforce), not around source systems | BtDW Ch. 2 (definition of the data warehouse) | done | The EDW is organized around subjects: geography, store, customer, product, promotion, employee, sales (order, line, order promotion) and workforce (shift). Table names follow the business, not the source system. |
| N02 | Integrated: one key, one encoding and one unit per concept, whatever the source | BtDW Ch. 2 | done | One warehouse key per concept (`edw_key`), one encoding per code (staging trims and normalizes phones and emails), money in integer VND everywhere. With a single source the integration work is small; it grows with the delivery-partner challenge. |
| N03 | Time-variant: every record carries a time element and history is kept | BtDW Ch. 2 | done | Every row carries `load_date`; changing attributes are effective-dated (`eff_from`, `eff_to`); transactions keep every version with `updated_at` and `superseded_at`. |
| N04 | Nonvolatile: loaded data is not updated in place; corrections arrive as new versions | BtDW Ch. 2 | deviation | Transactions and the five changing attributes are never overwritten. Two exceptions, both because the source overwrites them and no base requirement needs their past: promotion end-date edits overwrite `promotion.ends_on`, and attributes that never change in the base data (names, codes, category, size, hire date, geography names) are held at their latest value. A change to one of them would be a new history table, not an in-place update. |

## Core design

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| N05 | The EDW follows a corporate data model normalized to 3NF: no repeating groups, no partial or transitive dependencies | BtDW Ch. 3 (the data model: ERD, data item sets, physical model) | done | No repeating groups; every table has a single-column or composite key and no partial or transitive dependency. Per table: geography is three tables (ward to district to province); `store` holds `ward_key`, not district or province; `customer` holds personal attributes only, tier and address are in their own histories; `product` holds `category_key`, not the category name; `sales_order` holds keys only (store, customer, cashier, channel), never names or totals; `order_line` and `order_promotion` hang off the order (composite keys with `line_no` and `promotion_key`); order gross and net are not stored (they are derived, N14). |
| N06 | The EDW keeps data at the lowest useful grain | BtDW Ch. 4 (granularity) | done | Order line, order promotion and shift grain, every landed version. Nothing is summarized. |
| N07 | Warehouse keys are independent of source keys; source keys are kept for lineage | BtDW (integration, topic) | done | Warehouse keys are 63 bits of an MD5 of the entity name and the source key (`edw_key`): independent of the source key type, identical on full refresh and incremental runs, so no key-map table is needed. The source keys stay on every entity for lineage. |
| N08 | Changing attributes are stored as effective-dated records (from and to dates), not overwritten | BtDW (continuous versus discrete records, topic) | done | Five history tables, one per changing subject area: `customer_tier_history`, `customer_address_history`, `product_price_history`, `store_status_history`, `employee_assignment_history`. A record opens only when a tracked attribute changes, effective from the business time of the change (`updated_at`), with exactly one open record per key (dbt test). The first record is effective from the first version's `updated_at`: the EDW states only what it knows. |
| N09 | Reference data (tiers, channels, geography) is managed in the EDW with its history | BtDW (reference data, topic) | done | Geography, channel, tier and category are EDW tables with warehouse keys. They never change in the base data, so they hold the latest landed row with its load date (see N04); the admin-merger challenge will test what a reference change costs. |
| N10 | Transactions keep every landed version with its load date and a current-version flag | BtDW Ch. 2 (nonvolatile); project design 6.1 | done | `sales_order`, `order_line`, `order_promotion` and `shift` keep every landed version with `load_date`, `is_current` and `superseded_at`. Tested: version counts per order equal the landing, exactly one current version per key (dbt test). |

## Factory architecture

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| N11 | Integration and transformation happen before the EDW (here: staging plus core transforms), not inside the marts | CIF (integration and transformation layer) | done | Cleaning lives in shared staging; integration (warehouse keys, history) in the core. The mart only reshapes. |
| N12 | Data marts are fed only from the EDW, never from staging or sources | CIF (data marts fed by the data warehouse) | done | Mart models reference only core models (tested on the dbt manifest); the core references only staging. |
| N13 | Marts are shaped for their users; the dimensional form is the usual CIF choice | CIF (data mart types) | done | The mart is a star: SCD2 dimensions with first versions from the beginning of time, a line-grain sales fact with allocated discounts, a promotion bridge and a shift fact. It turns out row for row identical to the Kimball star (except the channel and promotion keys, which reuse EDW warehouse keys). That is the expected CIF result: the difference is in the core, in build cost and in how change propagates, not in the mart. |
| N14 | Derived and summarized data belong in the marts, not in the EDW | CIF (data warehouse versus data marts) | done | The EDW stores no derived measures (no order totals, no allocated discounts, no shift hours). Those live in the mart: allocated discount, gross and net per line, shift hours, merged customer versions. |

## Allowed derived columns

- In the EDW: warehouse keys, effective dates, current-version flags, load dates. Nothing else derived (N14).
- In the mart: the same derived columns the Kimball checklist allows, since the mart is dimensional.

## Shared rules

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| C01 | No structure exists only to serve a future challenge | Design 12.2 | done | Nothing serves a future challenge. The five history tables are the ones the base requirements need (tier, address, price, store lifecycle, assignment). |
| C02 | Every table and column is justified by the base requirements or a row above | Design 12.2 | done | Every core column is a source attribute, a warehouse key or history housekeeping; every mart column follows the Kimball checklist's allowed list. |
| C03 | No aggregate built for a specific question | Design 6, 12.6 | done | No aggregate tables in either layer. |
| C04 | Derived columns only from the allowed list | Design 12.2 | done | EDW: warehouse keys, effective dates, current flags, load dates and `superseded_at` (when the successor arrived). Mart: decoded names, flattened geography, calendar attributes, SCD housekeeping, allocated discount, gross and net, shift hours. |
| C05 | Incremental build equals a full refresh | Design 6 | done | Tested: building up to 2025-06-20 then loading the remaining days incrementally gives the same rows as a full build in all 30 tables. Histories, transactions, the bridge and the facts are incremental (changed keys, delete and insert); reference, entity and dimension tables are rebuilt each run, with deterministic keys so incremental facts keep pointing to the right rows. |
| C06 | Every table a question reads lives in `three_nf.duckdb`; tuning limited to materialization and sort order | Design 6, 12.6 | done | Both layers are materialized in `three_nf.duckdb`; only table and incremental materializations, no sort-order tuning. |
