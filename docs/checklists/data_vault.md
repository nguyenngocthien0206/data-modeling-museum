# Data Vault 2.0 review checklist

Source: Dan Linstedt and Michael Olschimke, *Building a Scalable Data Warehouse with Data Vault 2.0*, Morgan Kaufmann, 2016 (abbreviated "DV2"). Rows cite chapters where checked; otherwise the topic.

See [README.md](README.md) for how statuses work.

## Architecture

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| DV01 | The raw vault stores source data as delivered; only hard rules (typing, normalization of keys) are applied before it | DV2 Ch. 2 (hard and soft business rules) | done | The raw vault stores staged columns as delivered. Only hard rules are applied before it: typing, trimming and phone and email normalization in shared staging, and the hash recipe (DV07). |
| DV02 | Soft business rules live in the business vault or the information marts, never in the raw vault | DV2 Ch. 2 | done | Point-in-time logic (deriving intervals from business time), discount allocation, gross and net, shift hours and the merged dimension versions live in the business vault or the information mart, never in the raw vault (test: no end dates, current flags or measures in hubs, links or satellites). |
| DV03 | The business vault is sparse: only computed structures that downstream layers need | DV2 Ch. 2; Ch. 5 (computed satellites); Ch. 6 | done | The business vault has three PITs (customer, product, store) and one bridge over order lines, because every mart dimension with several satellites or a driving-key link and every sales fact need them. No computed satellites: nothing downstream needs one. |
| DV04 | Information marts are built from the raw and business vault only | DV2 Ch. 2; Ch. 14 (loading the dimensional information mart) | done | Information mart models read only raw and business vault models (tested on the dbt manifest). |

## Hubs

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| DV05 | One hub per core business concept, holding only hash key, business key, load date and record source | DV2 Ch. 4 (hubs) | done | Seven hubs (customer, store, product, employee, promotion, order, ward), each with hash key, business key, load date and record source only. A hub is fed by every source that carries its key (orders, lines and shifts feed store, product and employee hubs too). |
| DV06 | Business keys are the keys the business uses; where a source id is used instead, the choice is documented | DV2 Ch. 4 (business keys) | deviation | The source ids (`customer_id`, `store_id`, `product_id`, `order_id`) are used as business keys: they are what the POS and the staff use, and no better business key exists in the single source. `store_code` and `sku` are candidates but are attributes in the source. Ward uses its code. |
| DV07 | Hash keys follow one documented recipe: trim, upper case, fixed delimiter, null replacement, MD5 | DV2 Ch. 11 (hashing in the data warehouse) | done | `dv_hash`: cast to text, trim, upper case, null or empty replaced by `-1`, `||` delimiter, MD5, upper-case hex. Hash diffs use the same recipe without upper case. Documented in ADR-0003. |

## Links

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| DV08 | Links model relationships and units of work between hubs and carry no descriptive attributes | DV2 Ch. 4 (links) | done | Eight links (order-customer, order-store, order-employee, order-line, order-promotion, customer-ward, store-ward, shift) hold only hash keys, dependent child keys, load date and record source. |
| DV09 | Links are many-to-many by design, even when the source relationship is one-to-many today | DV2 Ch. 4 | done | Every link is a separate table keyed by the combination of its hubs, so a many-to-many relationship needs no remodeling. Order to store and order to customer are one-to-many today. |
| DV10 | A dependent child key is used where the relationship needs a sequence (order line number) | DV2 Ch. 4 (dependent child) | done | `link_order_line` has `line_no` as dependent child; `link_shift` has `shift_id` as dependent child, so a shift is a unit of work between an employee and a store. |

## Satellites

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| DV11 | Satellites hold descriptive context with load date, record source and hash diff, and have exactly one parent | DV2 Ch. 4 (satellites) | done | Every satellite has one parent (a hub or a link), hash diff, load date and record source, and carries `updated_at` as delivered (not hashed). Twelve satellites. |
| DV12 | Satellites are split by rate of change and by source system | DV2 Ch. 4 (splitting satellites) | done | Split by rate of change: product attributes apart from `sat_product_price`; member personal data apart from membership (tier). One source system, so no split by source. |
| DV13 | Personal data sits in its own satellite, separate from non-sensitive context | Common DV 2.0 practice (split by data classification); chapter not checked | done | `sat_customer_pii` holds name, phone, email, birth date, gender and address line, apart from `sat_customer_membership`. Employee names stay in `sat_employee`: the erasure challenge is about members. |
| DV14 | Effectivity satellites track begin and end of driving-key relationships (customer to ward, store to ward) | DV2 Ch. 5 (effectivity satellites) | done | `eff_sat_customer_ward` and `eff_sat_store_ward`, driving key customer and store. A move inserts two rows with one load date: the new link active, the old one inactive, both effective from the business time of the move. Tested on a fixture. |
| DV15 | Voided or deleted source records are tracked (status tracking or a status attribute), never removed | DV2 Ch. 5 (status tracking satellites) | done | A void arrives as a new `sat_order` row with status `voided`; nothing is removed. The source never hard-deletes, so no record-tracking satellite is needed. |

## Loading

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| DV16 | Loads are insert-only; nothing in the raw vault is updated in place (end dates, if any, are derived) | DV2 Ch. 12 (loading the Data Vault) | done | All raw vault and business vault models use the append strategy; nothing is updated or deleted. End dates are derived downstream from the next row's business time. |
| DV17 | Load date is when the data arrived in the warehouse (`_load_date`), never a business date | DV2 Ch. 4; Ch. 11 | done | `load_date` is the staging `_load_date`, when the extract arrived. Business time travels as `updated_at` in the payload. |
| DV18 | Several versions of one key in a single batch are all loaded, in order | DV2 Ch. 12 | done | A batch reads every version landed after the newest stored load date and compares versions of one key in order (`load_date`, `updated_at`). Tested: one multi-version load equals day-by-day loads, on a fixture and on small. |
| DV19 | Hubs, links and satellites load without dependencies on each other, thanks to hash keys | DV2 Ch. 2; Ch. 12 | done | Hubs, links and satellites compute their own hash keys from staging and do not reference each other; dbt can run them in parallel. Only PITs, the bridge and the mart depend on them. |
| DV20 | Raw vault structures are generated from the macro library, not hand-written one by one | DV2 Ch. 3 (automation in the methodology) | done | Every raw vault model is a single macro call; PITs too. The bridge and the mart are hand-written. |

## Query assistance

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| DV21 | PIT tables per hub give satellite lookups per snapshot date | DV2 Ch. 6 (point-in-time tables) | deviation | PITs exist for customer, product and store, but with one row per key per load date on which a satellite changed, not one per calendar day. A full daily grid would be about 219 million rows for customers at the large scale (400 thousand members times 548 days). Look-ups between change days take the latest snapshot at or before the date. Agreed with the owner; ADR-0003. |
| DV22 | Ghost records (zero keys) let PIT lookups use inner joins | DV2 Ch. 6 | done | Every satellite has a ghost row (zero key, load date 1900-01-01); PIT pointers fall back to it, so every look-up is an inner join (tested on a fixture and on small). |
| DV23 | Bridge tables shortcut frequently used link paths | DV2 Ch. 6 (bridge tables) | done | `bridge_order_line` resolves each order line to its order, product, store, member (zero key for guests) and cashier once; every sales question and the fact start from it. |
| DV24 | Static code lists (channel, tier) are reference tables, not hubs | DV2 Ch. 6 (reference tables) | done | Channel, tier, product category, district and province are reference tables (`ref_*`), not hubs. |

## Allowed derived columns

- Hash keys and hash diffs (DV2 Ch. 4, Ch. 11).
- Anything in the business vault: computed satellites, PIT, bridge (DV2 Ch. 5, Ch. 6).
- In the information mart, the same derived columns the Kimball checklist allows, since the mart is dimensional (DV2 Ch. 14).
- Nothing derived in the raw vault.

## Shared rules

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| C01 | No structure exists only to serve a future challenge | Design 12.2 | done | Nothing serves a future challenge. The PII split is the design's own requirement (sensitivity), not a preparation for the erasure challenge. |
| C02 | Every table and column is justified by the base requirements or a row above | Design 12.2 | deviation | Every structure is justified by the base requirements, with one shortcut: an employee's home store is kept as `home_store_id` in `sat_employee` instead of a link with an effectivity satellite, because no requirement navigates from employee to home store. A challenge that needs it pays for the link. |
| C03 | No aggregate built for a specific question | Design 6, 12.6 | done | No aggregate tables in any layer. |
| C04 | Derived columns only from the allowed list | Design 12.2 | done | Raw vault: hash keys and hash diffs only. Business vault: PIT pointers and bridge keys. Mart: the Kimball list (decoded names, flattened geography, calendar attributes, SCD housekeeping, allocated discount, gross and net, shift hours). |
| C05 | Incremental build equals a full refresh | Design 6 | done | Tested: a bulk load up to 2025-06-27, then one load per day, gives the same rows as one full load in all 48 tables. |
| C06 | Every table a question reads lives in `data_vault.duckdb`; tuning limited to materialization and sort order | Design 6, 12.6 | done | All layers are materialized in `data_vault.duckdb`; incremental append for the vault, table or incremental for the mart, no sort-order tuning. |
