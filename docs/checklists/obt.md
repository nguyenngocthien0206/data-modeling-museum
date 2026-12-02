# One Big Table review checklist

One Big Table has no single canonical book. The rows below summarize what practitioner and vendor guidance recommends, plus the project rules from design section 6.4. Because the canon is thin, every row states where it comes from, and the "Project" rows are this repository's interpretation, open to challenge by PR.

Sources:

- Fivetran blog, star schema versus OBT benchmark, <https://fivetran.com/blog/star-schema-vs-obt> (benchmark on Redshift, Snowflake and BigQuery; flat tables mostly faster, about three times the storage).
- Google Cloud, BigQuery documentation, "Use nested and repeated fields", <https://docs.cloud.google.com/bigquery/docs/best-practices-performance-nested> (nested and repeated fields as the preferred way to denormalize one-to-many data).
- InterWorks, "Comparing Query Performance of Star Schemas vs. Flat Tables" (2024), <https://interworks.com/blog/2024/03/12/comparing-query-performance-of-star-schemas-vs-flat-tables/>.
- dbt Labs, "How we structure our dbt projects", <https://docs.getdbt.com/best-practices/how-we-structure/1-guide-overview> (staging, intermediate and marts layers).

See [README.md](README.md) for how statuses work.

## Layers

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| O01 | Wide tables are built from a tested intermediate layer, never straight from raw sources | dbt Labs (intermediate layer); Project (design 6.4) | done | `obt_sales` and `obt_shifts` read only the intermediate layer; the intermediate layer reads only staging (tested on the dbt manifest). |
| O02 | The intermediate layer holds reusable building blocks (histories, corrected orders), not question-specific results | dbt Labs; Project | done | Seven building blocks: version histories of member, product, store and employee; corrected order lines with their header; promotions per order as a list; corrected shifts. None is shaped for one question. |

## Wide tables

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| O03 | One wide table per business process (`obt_sales`, `obt_shifts`); each extra table is recorded and counted | Project (ADR-0004) | done | Two wide tables, one per process. No extra table: Q06 reads the price version carried on each sales row (ADR-0004). |
| O04 | The grain of each wide table is declared and tested | Project | done | `obt_sales`: one row per order line (`order_id`, `line_no`); `obt_shifts`: one row per shift. Both tested. |
| O05 | Descriptive attributes are denormalized into the row, so the main questions need no joins | Fivetran; InterWorks | done | Store, member, product and cashier attributes are on the row, so no question joins a table to fetch an attribute. Five of ten questions need no join at all; the others only join derived sets with each other (cohorts in Q04, price changes to sales in Q06, comparable stores in Q09), drill across to `obt_shifts` (Q07) or join lines of the same order (Q10). |
| O06 | One-to-many and many-to-many context (promotions per order) is kept as nested repeated fields (`LIST<STRUCT>`), not by fanning out rows | BigQuery docs | done | `order_promotions` is a `LIST<STRUCT<promotion_id, promo_code, discount_amount>>` repeated on each line of the order. |
| O07 | Changing attributes appear as explicit as-was and as-is columns with distinct names (for example `customer_tier_at_order`, `customer_tier_current`) | Project | done | Pairs: tier, ward and province of the member; store status; list price; cashier role (`_at_order` and `_current`); employee role and home store on shifts (`_at_shift` and `_current`). |
| O08 | Order-level measures cannot be double counted when summed over line rows (allocation, or a first-line flag), and the rule is documented | Project | done | Both patterns, each for its own value. The order discount is allocated to lines (largest remainder), so `discount_amount` and `net_amount` add up. `is_order_first_line` marks one line per order for the order-level promotion list. A dbt test checks per order that both equal the order discount; a pytest checks that unnesting on every line would overcount. |
| O09 | Every column is documented with its meaning and its time semantics (as-was or as-is) | Project | done | Every column of both wide tables has a description stating its meaning and whether it is as-was, as-is or stable (`_presentation.yml`). |

## Operations

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| O10 | The incremental strategy is documented: which upstream change rewrites which rows (for example a current-tier change rewrites every row of that customer) | Project | done | Documented in each model and in ADR-0004. An order is rewritten when the order, a line or its promotions change, or when its member, product, store or cashier gets a new version. A tier change rewrites every line of that member; a price change every line of that product. |
| O11 | Storage growth from duplication is measured, not assumed | Fivetran (storage) | done | Storage and rows changed per day are measured by `museum bench` like every other model. The storage metric itself has a known flaw (free blocks), tracked as a separate fix. |

## Allowed derived columns

- As-was and as-is pairs for every changing attribute (O07).
- Date parts of the order timestamp (date, week, month, quarter, hour).
- Allocated order-level measures or a first-line flag (O08).
- Customer-level lifetime attributes commonly precomputed in wide tables (for example first order date), only if they serve the base requirements broadly, and each one listed in the PR.

## Shared rules

| ID | Item | Source | Status | Notes |
|---|---|---|---|---|
| C01 | No structure exists only to serve a future challenge | Design 12.2 | done | Nothing serves a future challenge. |
| C02 | Every table and column is justified by the base requirements or a row above | Design 12.2 | done | Every column is a source attribute, an as-was or as-is variant of one, a date part, an allocated measure, the first-line flag, or the price version columns that let Q06 run on the sales table (listed in the PR). |
| C03 | No aggregate built for a specific question | Design 6, 12.6 | done | No aggregate tables; both wide tables are at atomic grain. |
| C04 | Derived columns only from the allowed list | Design 12.2 | deviation | All derived columns are on the allowed list, except two: `list_price_at_order_since` (when the price in effect started) and `list_price_at_order_replaced` (the price it replaced). They describe the as-was price version rather than a new measure, and they spare a separate price history table. |
| C05 | Incremental build equals a full refresh | Design 6 | done | Tested: building up to 2025-06-20 then loading the remaining days incrementally gives the same rows as a full build in all 9 tables, including as-is columns rewritten on old rows. |
| C06 | Every table a question reads lives in `obt.duckdb`; tuning limited to materialization and sort order | Design 6, 12.6 | done | Both layers are materialized in `obt.duckdb`; table and incremental materializations only, no sort-order tuning. |
