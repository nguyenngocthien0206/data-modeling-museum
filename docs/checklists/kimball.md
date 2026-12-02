# Kimball review checklist

Source: Ralph Kimball and Margy Ross, *The Data Warehouse Toolkit: The Definitive Guide to Dimensional Modeling*, 3rd ed., Wiley, 2013. Chapter 2 ("Kimball Dimensional Modeling Techniques Overview") is the official catalogue of techniques; most rows cite it with the technique's name, plus the case-study chapter where the technique is worked through.

See [README.md](README.md) for how statuses work.

## Design

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| K01 | Each business process (sales, shifts) goes through the four-step design: select the process, declare the grain, identify dimensions, identify facts | Ch. 2 (Four-Step Dimensional Design Process); Ch. 3 | done | Two processes: sales (order line) and staffing (shift). Grain, dimensions and facts declared in `_kimball.yml`. |
| K02 | The grain of every fact table is declared in business terms and written in its YAML | Ch. 2 (Declare the Grain); Ch. 3 | done | `fct_sales_line`: one row per order line, final version. `fct_shift`: one row per worked shift of one employee. |
| K03 | Fact tables are at the atomic grain the process captures | Ch. 2 (atomic grain); Ch. 3 | done | Both facts are at the lowest grain the source records; no pre-aggregation. |
| K04 | A bus matrix documents which conformed dimensions each process uses | Ch. 2 (Enterprise Data Warehouse Bus Matrix); Ch. 4 | done | Bus matrix: sales line uses date, store, customer, product, employee (cashier), channel, promotion (via bridge); shift uses date, store, employee. Store, employee and date are conformed across both. |

## Dimensions

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| K05 | Store, product, date, customer, employee and promotion are conformed: one dimension shared by every fact that uses it | Ch. 2 (Conformed Dimensions); Ch. 4 | done | One `dim_store`, `dim_employee`, `dim_date` shared by both facts; customer, product, channel and promotion used by sales only. |
| K06 | Every dimension has a surrogate key; the natural key is kept as an attribute | Ch. 2 (Dimension Surrogate Keys); Ch. 3 | deviation | Surrogate keys are deterministic: natural id times 1000 plus the version number. A full refresh and an incremental run must assign identical keys (ADR-0001), and this avoids a key-map table. Facts never rely on the key's meaning. Natural keys are kept as attributes. |
| K07 | A calendar date dimension exists and facts reference it | Ch. 2 (Calendar Date Dimensions); Ch. 3 | done | `dim_date` from 2019 to 2026, `date_key` yyyymmdd on both facts. |
| K08 | Facts never carry a null dimension key; unknown or not-applicable rows are used instead (for example guest orders) | Ch. 2 (null attributes and null foreign keys) | done | Guest orders use the guest customer row (-1); unpromoted orders use promotion group -1 linked to the 'No promotion' member. dbt not_null and relationship tests on every fact key. |
| K09 | The order number is a degenerate dimension on the fact | Ch. 2 (Degenerate Dimensions); Ch. 3 | done | `order_id` and `line_no` on `fct_sales_line`, `shift_id` on `fct_shift`. |
| K10 | Dimensions are flattened (geography rolled into the dimension that uses it); any snowflaking is justified | Ch. 2 (Flattened Many-to-One Hierarchies; Snowflaked Dimensions) | deviation | Geography is kept once as `dim_geography` (ward grain, type 2) and flattened into `dim_store` and `dim_customer` at load time, as of each row's start. A district or province rename on its own would not open a new ward version; it never happens in the base data. |
| K11 | Attributes are descriptive, decoded values, not bare codes | Ch. 3 (dimension attributes) | done | Tier, category and geography names decoded onto the dimensions; codes kept alongside. |

## History

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| K12 | The SCD technique is chosen per attribute and documented (type 1 or type 2, and why) | Ch. 2 (Slowly Changing Dimension Techniques); Ch. 5 | done | Customer: type 2 on tier and address, type 1 on name, phone, email, birth date, gender. Product, store, employee: type 2 on every tracked attribute (employee name type 1). Channel and promotion: type 1. Rationale in model headers and ADR-0001. |
| K13 | Type 2 rows carry effective date, expiration date and a current row indicator | Ch. 5 (Type 2: Add New Row) | done | `valid_from` (1900-01-01 for a key's first version, the change time after that), `valid_to` (9999-12-31 when open), `is_current`, `version_number`; checked by the `kimball_scd2_intervals` test. |
| K14 | Each fact row points to the dimension version in effect when the event happened | Ch. 5; Ch. 19 (surrogate key pipeline) | done | ASOF join on the order or shift time; tested on every fact row, late facts included. |
| K15 | As-is reporting works next to as-was: current values reachable through type 1 columns on the type 2 row or a durable key (type 6 or type 7), choice documented | Ch. 5 (Type 6, Type 7) | done | Type 7: the fact carries durable natural keys (`customer_id`, `store_id`, `product_id`, `employee_id`) next to the version keys, so any report can join the current row. |

## Facts

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| K16 | Facts are numeric and additive where possible; ratios are computed at query time, not stored | Ch. 2 (Additive, Semi-Additive, Non-Additive Facts) | done | Quantity, gross, discount, net and shift hours are additive; unit price is kept as a non-additive reference; shares are computed in queries. |
| K17 | Order-level facts (discount) are allocated to the line grain, so facts sum correctly at any level | Ch. 6 (Allocating Header Facts to the Line Item Level) | done | Order discount allocated to lines in proportion to gross, largest remainder rounding; a singular test proves the lines of every order add up to its discount. |
| K18 | Different processes and grains live in separate fact tables (sales lines, shifts); no mixed grain | Ch. 2 (fact table grain) | done | Sales lines and shifts live in separate facts. |

## Many-to-many

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| K19 | Promotions per order are a multivalued dimension, modeled with a group key on the fact and a bridge table | Ch. 2 (Multivalued Dimensions and Bridge Tables); Ch. 14 (multivalued diagnoses) | deviation | Bridge with a group key on the fact, as in the Toolkit. Because the weights are each promotion's share of the order's discount, combinations almost never repeat, so in practice there is one group per promoted order and the group key is the order id. |
| K20 | The bridge carries a weighting factor that sums to 1 per group; weighted and impact use are documented | Ch. 14 (weighting factor) | done | Weights sum to 1 per group (singular test). Weighted reports multiply by the factor; impact reports ignore it. Equal weights are used when an order's discount was corrected down to zero. |

## Loading

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| K21 | Late-arriving facts get the dimension version valid at event time, not the current one | Ch. 2 (Late Arriving Facts); Ch. 19 (late arriving data handler) | done | Late facts get the version valid at the order time (tested on every fact row). The first version of each key is valid from the beginning of time, so facts that predate the first extracted row (a member who joined years ago, a new hire's shift before HR wrote the row) still find a version. |
| K22 | Corrections to facts follow one documented rule (replace the rows, or add adjustment rows) | Ch. 19 (fact table loading) | done | Corrections replace the fact rows of the corrected order (incremental delete and insert by order), so the fact always shows the final version; no adjustment rows. |
| K23 | Every model, column, grain and SCD type is documented in YAML | Ch. 19 (metadata) | deviation | Every model is described in `_kimball.yml` with its grain and SCD types, and every key column is tested; non-key columns are not described one by one yet. |

## Allowed derived columns

- Decoded descriptions, hierarchy levels flattened into a dimension, calendar attributes in the date dimension (Ch. 2, Ch. 3).
- SCD housekeeping: effective date, expiration date, current indicator (Ch. 5).
- Allocated discount, gross and net amounts on the line fact (Ch. 6).
- Aggregated facts as dimension attributes (for example a customer's first purchase date), only if they serve the base requirements broadly, and each one listed in the PR (Ch. 2, Aggregated Facts as Dimension Attributes).

## Shared rules

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| C01 | No structure exists only to serve a future challenge | Design 12.2 | done | Nothing serves a future challenge. `dim_geography` being type 2 comes from the base requirements (history of geography), not from the merger challenge. |
| C02 | Every table and column is justified by the base requirements or a row above | Design 12.2 | done | Every table serves the two processes; every column is a source attribute, a decoded name, a key or SCD housekeeping. |
| C03 | No aggregate built for a specific question | Design 6, 12.6 | done | No aggregate tables. |
| C04 | Derived columns only from the allowed list | Design 12.2 | done | Derived columns used: decoded names, flattened geography, calendar attributes, SCD housekeeping, allocated discount, gross and net, shift hours (end minus start). No aggregated facts as dimension attributes. |
| C05 | Incremental build equals a full refresh | Design 6 | done | Tested: building up to 2025-06-20 then loading the remaining days incrementally gives the same rows as a full build in all 11 tables. |
| C06 | Every table a question reads lives in `kimball.duckdb`; tuning limited to materialization and sort order | Design 6, 12.6 | done | All tables are materialized in `kimball.duckdb`; only table and incremental materializations, no sort-order tuning yet. |
