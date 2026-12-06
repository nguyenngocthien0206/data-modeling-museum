# Design: data-modeling-museum

One coffee chain, four data models. This document describes how the repository is built, how the four models are compared, and the rules that keep the comparison fair. It is the reference for every issue and PR.

Status: version 2.

## 1. Purpose

The debate "Kimball or Data Vault or One Big Table" usually runs on personal experience. This repository builds all four contenders on the same data, makes them answer the same questions, puts them through the same business changes, and measures the results.

The goal is not to crown a winner. The goal is to show which model fits which situation, with numbers behind each claim. Choosing a model is a trade between upfront build effort, daily operating cost, how easily new people can query it, and how much a team has to coordinate when the business changes. Every metric below exists to make one side of that trade visible.

The four models:

| Model | Core layer | Presentation layer | Canon |
|---|---|---|---|
| `3nf` | Normalized, integrated, time-variant enterprise warehouse | Dimensional data mart built from the core | Inmon, Corporate Information Factory |
| `kimball` | Star schema with conformed dimensions (core and presentation are the same) | Same | Kimball Group, The Data Warehouse Toolkit, 3rd ed. |
| `data_vault` | Raw vault (hubs, links, satellites) plus a thin business vault (PIT, bridge) | Information mart | Linstedt and Olschimke, Building a Scalable Data Warehouse with Data Vault 2.0 |
| `obt` | Intermediate layer that prepares clean, history-aware building blocks | One wide table per business process | Common practice on columnar engines |

All four read from one shared staging layer, so any difference after staging comes from modeling alone. Each model is measured at both its core and its presentation layer.

## 2. Five evaluation axes

| Axis | Question it answers | Main metrics |
|---|---|---|
| Correctness | Does it give the right answer? | Match against independent reference answers |
| Consumption | Is it easy and fast to query? | SQL complexity, query time |
| Production | What does it cost to build and run every day? | Full build time, daily incremental time, storage, code size |
| Evolution | What does a business change or extension cost? | Files and models touched, lines changed, share of additive change, regressions, backfill cost |
| Governance | Can it erase personal data, reproduce old reports, trace lineage? | Tables and rows touched, intervention time, automated verification |

There is no total score. The axes are never summed. Findings are written per situation (section 12.7).

## 3. Source system

A simulated OLTP point-of-sale and membership system for a coffee chain in Vietnam. It is the single input for all four models.

### 3.1 Tables

| Table | Key | Main columns | Mutability |
|---|---|---|---|
| `province` | `province_code` | `province_name` | Rare changes |
| `district` | `district_code` | `province_code`, `district_name` | Rare changes |
| `ward` | `ward_code` | `district_code`, `ward_name` | Rare changes |
| `store` | `store_id` | `store_code`, `store_name`, `ward_code`, `address_line`, `opened_on`, `closed_on`, `status` | Overwritten |
| `channel` | `channel_code` | `channel_name` (`dine_in`, `takeaway`) | Static |
| `membership_tier` | `tier_code` | `tier_name`, `rank`, `min_spend_12m` | Static |
| `customer` | `customer_id` | `full_name`, `phone`, `email`, `date_of_birth`, `gender`, `address_line`, `ward_code`, `tier_code`, `joined_at` | Overwritten |
| `product_category` | `category_id` | `category_name` | Static |
| `product` | `product_id` | `sku`, `product_name`, `category_id`, `size`, `list_price`, `is_active` | Overwritten |
| `promotion` | `promotion_id` | `promo_code`, `promo_name`, `promo_type`, `promo_value`, `starts_on`, `ends_on` | Overwritten |
| `employee` | `employee_id` | `full_name`, `home_store_id`, `role`, `hired_on`, `terminated_on` | Overwritten |
| `shift` | `shift_id` | `store_id`, `employee_id`, `shift_start`, `shift_end` | Inserted, sometimes corrected |
| `sales_order` | `order_id` | `store_id`, `customer_id` (null for guests), `cashier_employee_id`, `channel_code`, `ordered_at`, `status` (`completed`, `voided`) | Inserted, sometimes corrected |
| `order_line` | `order_id`, `line_no` | `product_id`, `quantity`, `unit_price`, `line_amount` | Inserted, sometimes corrected |
| `order_promotion` | `order_id`, `promotion_id` | `discount_amount` | Inserted, sometimes corrected |

Every table carries `created_at` and `updated_at`.

Like most real POS systems, the source keeps only the current state. When a customer changes tier or address, or a product changes price, the old value is overwritten. History exists only if the warehouse keeps it. That is exactly where the four models differ.

### 3.2 Business definitions

- Money is integer VND (`BIGINT`), as in a real Vietnamese POS. No minor units. The multi-currency challenge pays the cost of changing this, on purpose.
- `line_amount = quantity * unit_price`. `unit_price` is what was actually charged. It usually equals the list price in effect at order time, with a small share of manual overrides.
- Gross revenue of an order is the sum of its `line_amount`. Discount is the sum of its `order_promotion.discount_amount`. Net revenue is gross minus discount.
- Only `completed` orders count as revenue. A `voided` order counts for nothing.
- An order can carry zero, one or several promotions.
- All timestamps are local time (Asia/Ho_Chi_Minh) without time zone, as the source stores them. Weeks are ISO weeks starting Monday.
- Every main question is defined at a grain where the answer does not depend on how a model allocates order-level discounts to lines. Allocation is a modeling choice, and rounding must not decide correctness.

## 4. Data generation

### 4.1 Timeline

- Base period: 2024-01-01 to 2025-06-30 (547 days, 2024 being a leap year). It ends the day before Vietnam's 2025 administrative reorganization takes effect (2025-07-01), so the merger challenge can happen "live" after the base.
- Challenges append extra days after the base period. Each challenge is applied on its own to the frozen base, never on top of another challenge.

### 4.2 Daily extracts

The generator simulates the source day by day. At the end of each day it writes a delta extract of every table: all rows whose `updated_at` falls in that day, in their end-of-day state. This is the most common batch extraction pattern in practice.

```
data/<scale>/landing/<table>/load_date=YYYY-MM-DD/part-<name>.parquet
```

A partition can hold several parts: the day's own rows plus late or corrected rows produced by earlier days (each simulated day writes its own part, which is what lets days run in parallel). Each row carries `_load_date`. A key appears at most once per extract. Intra-day intermediate states are lost, exactly as they would be with a real watermark extract, and this loss is the same for every model and for the reference answers.

### 4.3 What changes over time

| Change | Rule |
|---|---|
| New members | Steady sign-ups through the period; 30 percent of members joined before it |
| Tier changes | On the 1st of each month, tier is recomputed from trailing 12-month net spend. Upgrades and downgrades both happen |
| Address moves | A small monthly share of members move, sometimes to another province |
| List price changes | Two chain-wide price rounds (coffee on 2024-07-01, all drinks on 2025-02-01) plus individual product changes at any time of day. A line is priced at the list price in effect at the order time, except about 1 percent of manual overrides |
| Store lifecycle | New stores appear as `planned` 30 days before opening, switch to `open` on the opening day, and their team is hired a week before. A few stores switch to `closed`; half their staff move to a nearby store, the rest leave. Members of a closed store buy elsewhere |
| Workforce | Hires and terminations, home store transfers |
| Promotions | Campaigns with date ranges, some extended or cut short a few days before they start; some orders stack two or three promotions |

### 4.4 Late and corrected data

- Late-arriving: on a share of store-days the POS is offline, and the whole day syncs 1 to 3 days later. Those rows keep `created_at` as the sale time and get `updated_at` as the sync time, so a watermark extract on `updated_at` picks them up on the sync day.
- Corrected: a share of orders are later fixed (line quantity or unit price changed, promotion discount adjusted) or voided, 1 to 10 days after they first landed. The fix arrives in a later extract with a new `updated_at`, and discounts stay capped at the order's gross.
- The source never hard-deletes rows. A watermark extract cannot see a deleted row, so cancellation is expressed as the `voided` status, as most POS systems do.
- Shifts are occasionally corrected (end time fixed).

Without late and corrected data, the comparison of history handling would be meaningless.

### 4.5 Realism and determinism

- Faker with locale `vi_VN` supplies the name lists (family, middle and given names) and a pool of street addresses. Names are composed in Vietnamese order (family, middle, given), because Faker's own vi_VN formats put the given name first. Faker fills small pools once and numpy picks from them, since calling Faker per person is too slow at the large scale.
- Phone numbers are unique 10-digit Vietnamese mobile numbers (they are the matching key in the delivery-partner challenge). Emails use reserved example domains, so no generated address can belong to a real person.
- Orders, lines and promotions are generated with numpy in daily batches and written with pyarrow.
- Every random stream is seeded from `(global_seed, table, day)`. The same seed always gives byte-identical parquet, and days can be generated in parallel.
- Province names are real (Ha Noi, TP. Ho Chi Minh, Binh Duong, Ba Ria - Vung Tau, Dong Nai, Hai Phong, Hai Duong, Da Nang, Quang Nam, Can Tho, Khanh Hoa and a few more). Districts and wards are simulated. The merger challenge follows the real 2025 provincial merges for these provinces, simplified to merges only (no ward splits).

### 4.6 Scale profiles

| Profile | Stores at start, opened, closed | Order lines (approx.) | Use |
|---|---|---|---|
| `small` | 8, 2, 1 | 180 thousand | CI, tests, development |
| `medium` | 40, 6, 3 | 3.5 million | Local checks before a large run |
| `large` | 150, 20, 8 | 30 million | Benchmark |

Profiles are YAML files. All profiles cover the full 547-day timeline so that every question (cohorts, year-over-year growth) is meaningful at every scale.

### 4.7 Truth manifest

The generator also writes `data/<scale>/truth_manifest.json` with facts it knows from its own simulation, computed independently of the files it wrote: landed, completed, voided, late and corrected order counts; final net revenue in total and per order date; completed orders per order date; tier upgrades and downgrades, address moves, price changes, promotion edits, store openings and closings; rows written per table; profile, seed and generator version. Tests recount the landed files and must match it exactly, and the reference answers are checked against it (section 8).

## 5. Landing and staging

### 5.1 Landing is an immutable archive

The landing zone keeps every daily extract forever and is never modified, like the bronze layer of a modern lakehouse. Consequences:

- Any model can be rebuilt from scratch at any time. When a challenge needs a rebuild, that is allowed, and its real cost (time and data reprocessed) is measured.
- This assumption weakens one claimed advantage of Data Vault and Inmon: being the only durable store of history. It is listed as a limitation (section 15) and recorded in ADR-0002.
- Erasing personal data must also purge the landing archive. That step is the same for all models and is reported separately.

### 5.2 Shared staging

A set of dbt views over the landing parquet, used by all four models:

- Type casting, trimming, consistent snake_case naming, code normalization (for example phone numbers to one format).
- Two shapes per table: `stg_<table>__versions` (every landed version with `_load_date` and `updated_at`) and `stg_<table>` (latest version per key).
- A dbt var `as_of_load_date` hides all extracts after a given date. This is how the pipeline simulates "today is day D" for incremental runs.

Staging contains no business logic and no modeling decisions. If a rule could reasonably be done differently by different models, it does not belong in staging.

## 6. The four models

General rules for all models:

- The presentation layer is kept at atomic grain. No aggregate table built for a specific question.
- No structure that only serves a challenge that has not happened yet (section 12.2).
- Every table a question reads is materialized inside the model's own DuckDB file.
- Incremental loads are supported for every structure that grows daily.

### 6.1 `3nf`: Inmon Corporate Information Factory

Core: the enterprise data warehouse (EDW), subject-oriented, integrated, time-variant and non-volatile.

- Normalized entities with their own warehouse keys and the source business keys: `geo_province`, `geo_district`, `geo_ward`, `store`, `customer`, `product_category`, `product`, `promotion`, `employee`, `channel`, `membership_tier`.
- Time variance through effective-dated history tables for attributes that change: `customer_tier_history`, `customer_address_history`, `product_price_history`, `store_status_history`, `employee_assignment_history`.
- Transactions (`sales_order`, `order_line`, `order_promotion`, `shift`) are non-volatile: each landed version is kept with its load date, and the current version is flagged. Corrections are visible, never overwritten.
- A history record opens only when one of its own attributes changes, and is effective from the business time of the change (`updated_at`), not the load date. Warehouse keys are hashes of the entity name and source key, so full and incremental builds agree without a key map (ADR-0006).
- Derived data (order totals, allocated discounts, shift hours) is not stored in the EDW; the mart computes it.

Presentation: a dimensional data mart derived from the EDW, as the CIF prescribes. Mart models are prefixed `nf_` in dbt (model names must be unique in a project) and aliased to the usual star names (`dim_customer`, `fct_sales_line`) inside `three_nf.duckdb`. It will look similar to the Kimball star. That is a finding, not a flaw: in a CIF the difference lives in the core, in build cost, and in how change propagates.

### 6.2 `kimball`: dimensional bus

Core and presentation are the same star schema.

- Dimensions: `dim_date`, `dim_store` (SCD2), `dim_product` (SCD2 on list price and descriptive attributes), `dim_customer` (SCD2 on tier and address, type 1 on personal attributes), `dim_geography` (SCD2, ward grain, flattened into store and customer), `dim_channel`, `dim_employee` (SCD2 on role, home store and employment dates), `dim_promotion`.
- Surrogate keys are deterministic (natural id times 1000 plus the version number), so a full refresh and an incremental run assign the same keys; recorded as a deviation in the Kimball checklist.
- SCD2 is built from staging versions with window functions (`valid_from`, `valid_to`, `is_current`), as incremental models. dbt snapshots are not used, see ADR-0001.
- Facts: `fct_sales_line` at order line grain, with order-level discount allocated to lines (proportional, largest remainder rounding so totals stay exact), and `fct_shift` at shift grain.
- Order to promotion is many-to-many: a promotion group key on the fact and `bridge_promotion_group` with a weighting factor, following the multivalued dimension pattern in the Toolkit.
- Guest orders point to an unknown member row in `dim_customer`.
- Facts point to the dimension version in effect at the event time through an ASOF join, so late-arriving facts get the right version. The first version of every key is valid from the beginning of time, so facts older than the first extracted row (a member who joined before the period, a new hire's first shift before HR wrote the row) still find a version.
- As-is reporting uses type 7: the facts also carry durable natural keys (`customer_id`, `store_id`, `product_id`, `employee_id`) that join to the current dimension rows.
- Promotion weights are each promotion's share of the order's discount, so groups rarely repeat and the group key is in practice the order id; group -1 is "no promotion".
- Corrections replace the affected fact rows through incremental delete and insert by order.

### 6.3 `data_vault`: Data Vault 2.0

Core: raw vault plus a thin business vault.

- Hubs: customer, store, product, employee, promotion, order, ward.
- Links: order-customer, order-store, order-employee, order-line (order to product with `line_no` as dependent child key), order-promotion, customer-ward, store-ward, shift (employee, store).
- Satellites split by rate of change and sensitivity: `sat_customer_pii` (name, phone, email, birth date, address line) separate from `sat_customer_membership` (tier). Product descriptive attributes separate from `sat_product_price`.
- Effectivity satellites for driving-key relationships (customer to ward, store to ward).
- Hash keys are MD5 over trimmed, upper-cased, delimited business keys. `load_date` comes from `_load_date`, `record_source` from the source table. Hash diffs detect changes, so a multi-version initial load and a daily load use the same code.
- Business vault: PIT tables for customer, product and store; a bridge over order lines. A PIT has one row per hub key per load date on which one of its satellites changed, not one per calendar day (a daily grid would be about 219 million rows for customers at the large scale); look-ups between change days take the latest snapshot at or before the date (ADR-0003).
- Every raw vault and business vault structure is insert-only (append). Satellites carry `updated_at` as delivered, unhashed; intervals for as-was answers are derived from it downstream.

Presentation: an information mart (star) built from PIT and bridge. Mart models are prefixed `dv_` in dbt and aliased to the usual star names inside `data_vault.duckdb`.

The packages automate_dv and datavault4dbt do not support DuckDB, so the model uses a small in-repo macro library (hash key, hub, link, satellite, effectivity satellite, PIT). Its lines are counted as framework code, separately from the model itself. See ADR-0003.

### 6.4 `obt`: One Big Table

Nobody builds a big table straight from raw sources, so there are two layers.

- Intermediate: deduplicated current rows, version histories for customer, product, store and employee, orders with corrections applied, promotions per order, corrected shifts.
- Presentation: one wide table per business process. `obt_sales` at order line grain, with as-was and as-is attributes side by side (for example `customer_tier_at_order` and `customer_tier_current`), list price in effect, and promotions stored as `LIST<STRUCT>` so the many-to-many relation does not fan out rows. `obt_shifts` at shift grain. Any additional table is recorded and counted. See ADR-0004.
- Order-level measures: the order discount is allocated to lines, and `is_order_first_line` marks one line per order for unnesting the promotion list. Incremental loads rewrite an order whenever the order or any entity it points to changes, because the as-is columns move.

## 7. Business questions

Ten main questions. All four models must answer all ten, at both layers.

| ID | Question | What it stresses |
|---|---|---|
| Q01 | Net revenue per store per ISO week | Baseline |
| Q02 | Net revenue per membership tier, by tier at order time and by current tier, with a guest bucket | SCD2 as-was vs as-is |
| Q03 | Per promotion: orders applied, total discount, gross and net revenue of those orders; plus a check row with distinct orders and total discount across all promotions | Many-to-many without double counting |
| Q04 | Monthly cohort retention: members grouped by month of first completed order, share buying again in months +1 to +6 | Per-customer time logic |
| Q05 | Net revenue per province of the member's home address, at order time and current | Geographic history |
| Q06 | For each list price change: units sold in the 14 days before and after; share of lines sold at the list price in effect | Point-in-time join |
| Q07 | Net revenue per worked shift hour, per employee per month | Second business process, range join |
| Q08 | Channel share of net revenue per store per month | Baseline |
| Q09 | Same-store sales growth per month versus the same month a year earlier, for stores open the whole of both months | Store lifecycle history |
| Q10 | Top 10 unordered product pairs bought in the same order, per quarter | Line grain self-join |

Layout of one question:

```
questions/q02_revenue_by_tier/
  question.yaml          # id, title, description, key columns, tolerance
  oracle.sql             # reference answer over raw landing
  kimball.sql
  3nf__core.sql
  3nf__mart.sql
  data_vault__core.sql
  data_vault__mart.sql
  obt__core.sql
  obt__mart.sql
```

Question SQL is plain DuckDB SQL, no Jinja, so it can be measured as written. For Data Vault, "core" means raw and business vault together, since PIT and bridge tables exist precisely to make the raw vault queryable.

Five hidden questions are added after the models are frozen (section 12.5).

## 8. Reference answers

- Each `oracle.sql` reads landing parquet directly and applies its own deduplication (latest version per key, voided orders removed). It never uses staging or any model, so a bug in staging cannot make all four models agree on a wrong answer.
- The oracle must work on raw landing because hidden questions and challenge questions get their oracles later, from the same data.
- The oracle itself is checked against `truth_manifest.json` (order count, daily revenue and similar invariants).
- Comparison: rows sorted by the key columns from `question.yaml`; integers compared exactly; ratios rounded to 6 decimals.
- pytest runs every question on every model and layer and fails on any mismatch. A performance number for a wrong answer is never reported.

## 9. Metrics

### 9.1 SQL complexity

Measured with sqlglot on every question file, never by hand.

- The SQL is parsed with the DuckDB dialect and pretty-printed by sqlglot first, comments dropped, so line counts do not depend on the author's style.
- Counted: lines, joins, CTEs, subqueries, window functions, distinct tables referenced.
- Definitions: a join is every `JOIN` (a comma join counts too); a subquery is a query nested in an expression or a `FROM` clause, including `EXISTS` and `IN`, but not a CTE body; distinct tables leave out CTE names and table functions such as `range()`.
- Reported per question, per model, per layer.

### 9.2 Query time

- Each model's queries run in a separate process on that model's DuckDB file only.
- `threads` (4) and `memory_limit` (4GB) are fixed and recorded.
- One warm-up run, then five timed runs. Report median, plus min and max.
- Only answers that match the reference are timed; the others are recorded as skipped (section 12, correct before fast). `museum bench` runs the correctness check itself and writes it as its own results file.
- Machine spec, DuckDB version and dbt version are written into every results file.

### 9.3 Build and incremental cost

- Full build: `dbt run --full-refresh` with a selector per model. Staging is timed separately.
- Daily incremental: build up to day D-7 with `as_of_load_date`, then load the next seven days one at a time. Report median time and rows changed per day. This is the real daily operating cost.
- `dbt run`, not `dbt build`: tests are a quality gate, not part of the load. Time is dbt's own elapsed time; wall time (with Python start-up and dbt parsing) is recorded next to it.
- Rows changed: the DuckDB adapter reports no row counts, so the model file is copied before each daily run and every table is compared with its copy afterwards. A row counts when it is new or different. Rewriting a row with identical values costs time but does not count as a change.
- The daily runs come first and the full build last, so the other metrics see the model built from scratch on all data.

### 9.4 Storage

Size of each model's DuckDB file, with table count and row count per layer. A table's layer is its folder under the model in dbt (`core`, `mart`, `raw_vault`, ...); a model with one layer, like Kimball, reports a single row.

- A DuckDB file never shrinks: blocks freed by a dropped or replaced table stay in the file until reused, and the bench rebuilds every model several times. The size reported is therefore that of a compact copy (every table copied into a new file with `COPY FROM DATABASE`), which is what the model occupies after a fresh load, whatever its build history. It is stable to about one block (256 KiB) between rebuilds, not to the byte: dbt builds tables in parallel, so a rebuilt table can store its rows in a slightly different order and compress to a slightly different size.
- The raw file size, its used and free blocks are recorded next to it, apart, so fragmentation from daily rebuilds stays visible. They are never added to the compact size.

### 9.5 Code size

Per model:

- Number of dbt models and files.
- Hand-written lines (non-blank, non-comment) of SQL, YAML and model-specific macros.
- Framework lines: shared macros written for the model family (the Data Vault macro library), counted separately.
- Generated lines: compiled SQL in `target/compiled`.

Hand-written lines approximate authoring effort. Compiled lines approximate what someone has to read when debugging. Compiled lines cover model SQL only, not the generic tests dbt compiles from YAML.

### 9.6 Results files and report

- `museum bench` writes one JSON per metric into `data/<scale>/results/`: `complexity`, `code_size`, `correctness`, `query_time`, `build`, `storage`, and `hidden` for the hidden questions (12.5). Every file follows `results/schema.json` (a versioned envelope with the machine spec, package versions and run settings, then raw records) and is checked against it when written and when read.
- `museum report` turns them into one markdown file per axis (`correctness.md`, `consumption.md`, `production.md`, and `evolution.md` and `governance.md` from the challenge results in `data/<scale>/challenges/`, section 10.1) plus `hidden.md`, one table per measure, and four charts (joins per question, query time, full build against daily incremental, file size). A model keeps one color in every chart; a core layer is the same color with a hatch.
- No table or chart adds two measures together, and nothing is ranked into a score (section 12.7).
- During development results stay in `data/<scale>/results/`. A published run commits `results/`, with the challenge results in `results/challenges/` and a `results/README.md` that records how the run was made, its scale, and what is missing or known to be wrong. The current `results/` is a preliminary run at `medium`, published when the project was paused; the full run at `large` replaces it.

## 10. Challenges

### 10.1 Mechanism

Each challenge lives in its own folder:

```
challenges/n1_1_admin_merger/
  challenge.yaml       # group, description, home-turf claims, new questions, old questions that must stay correct
  data.py              # generator extension: extra extracts after the base period, fixed seed
  questions/           # new questions with oracle.sql and per-model SQL
  shared/              # optional: overlay every model needs alike (staging), reported apart
  solutions/
    kimball/
      models/...       # overlay: new or changed files, same paths as in warehouse/
      questions/...    # overlay for main question SQL, if it had to change
      deleted.txt      # files removed, if any
      procedure.yaml   # operational steps, for example a selective full refresh
    3nf/ ...
    data_vault/ ...
    obt/ ...
```

`museum challenge run <id>` does, for each model:

1. Copy the frozen warehouse and questions into a temporary workspace.
2. Generate the challenge data on top of the base landing.
3. Apply the overlay and compute the diff with difflib: files changed, models touched, lines added and removed, additive share (added lines over all changed lines).
4. Run `procedure.yaml` step by step, timing each step and counting rows reprocessed. This is the backfill cost.
5. Run the new questions and every old question against oracles recomputed on the extended data. Report which old questions still pass and whether their SQL had to change.
6. Optionally, report the storage of the tables the solution names, and replay the last days one daily load at a time, as in 9.3.

`museum challenge diff <id> <model>` prints the logical diff for review. Overlays hold full file copies, so a GitHub PR shows more lines than the real change; reviewers use this command.

File formats:

- `challenge.yaml`: `id` (the folder name), `group` (`business_change`, `extension`, `governance` or `hidden`), `title`, `description`, `home_turf` (models and the claim the challenge tests), `data.seed`, `questions` (ids of the new questions in `questions/`), `regression` (`all`, or a list of main question ids) and optionally `incremental_days` (how many last days to replay one daily load at a time after the procedure, for challenges whose daily cost matters). A `hidden` challenge lists `hidden` (ids of hidden questions, 12.5) and has no `data` and no `data.py`: it adds no data.
- `data.py` (required unless the challenge adds no data): a function `extend(landing, seed, scale)` that writes new extracts after the base period with the generator's `LandingWriter`. It may only add files; the runner fails the run if an existing extract changes. A governance challenge may add two functions (10.3): `personal_values(landing, staging)`, the values that must disappear from every model, and `purge(landing)`, which cleans the landing archive. A purge replaces files and never writes into them, because the base landing is linked into the workspace.
- Overlay folders: `models/`, `macros/` and `tests/` land in `warehouse/`, `questions/` in `questions/`. `deleted.txt` lists removed files with the same paths.
- `shared/` (optional): an overlay every model needs alike, such as staging when the source schema changes. The runner applies it before the model's overlay and reports its diff once, apart (`shared_diff`); each model's diff is measured on top of it, so it holds only that model's work. `museum challenge diff <id> shared` prints it.
- `procedure.yaml`: `steps`, each with a `name` and either `dbt` (arguments for dbt, run in the workspace) or `sql` (a file in the solution folder, run on the model's DuckDB file). Each step records wall time, dbt nodes, rows changed and rows removed in the model's file, in total and per table touched (a table whose columns changed counts all its rows). Optionally `measured_tables`: tables of the model whose compact size and rows the result reports (the structures a challenge adds, for example an event table).
- Before the procedure the runner recreates the staging views over the extended landing; that setup is not timed. The workspace starts from the model's built files in `data/<scale>/warehouse/`, so `museum build` must have run for that model: the runner refuses a file without tables, such as the empty file dbt creates for every other model when it builds one.
- A hidden challenge's solution adds the answer files under `questions/hidden/<id>_<slug>/`. The runner loads the listed hidden questions from the workspace, so those files are the ones checked, next to the main questions.
- Result: `data/<scale>/challenges/<id>/<model>.json` with the diff metrics, every changed file, the procedure steps, the storage of the measured tables, the daily replay, the erasure checks of a governance challenge and the regression (per question and layer: correct or not, new or main, whether the model had to override its answer file, and the SQL complexity of each answer to a new question, counted as in 9.1).
- `challenges/_example/` is a small challenge, solved for Kimball only, that the tests use to exercise the framework. It is not part of the findings.

Challenges are independent. Each is applied to the frozen base only.

### 10.2 Catalogue

| ID | Group | Challenge | Scope |
|---|---|---|---|
| N1.1 | Business change | Administrative merger: from 2025-07-01 provinces merge, districts disappear, only province and ward remain. A government mapping table old ward to new ward is published. Reports must work under both old and new boundaries, and history before the merger must not change | MVP |
| N1.2 | Business change | One customer can have several phone numbers (one-to-one becomes one-to-many) | post-mvp |
| N1.3 | Business change | Menu prices differ by region | post-mvp |
| N2.1 | Extension | Delivery partner app as a new source with its own customer ids. Some customers match members by normalized phone, attributes can conflict (member system wins for profile data) | MVP |
| N2.2 | Extension | Inventory and ingredients: recipes, goods receipts with unit cost, stock counts, waste. Cross-domain question: cost of goods per cup per store per month | MVP |
| N2.3 | Extension | App event log (view menu, add to cart, remove from cart, checkout), roughly ten times the volume of order lines. Funnel and abandonment questions | MVP |
| N2.4 | Extension | Branches in another country: multiple currencies, multiple time zones | post-mvp |
| G1 | Governance | Erase one customer's personal data on request, including history; aggregate answers must stay correct | MVP |
| G2 | Governance | Reproduce exactly a report exported on a past date, after late and corrected data arrived | post-mvp |

### 10.3 Governance verification

G1:

- The challenge picks a set of customers with a fixed seed and emits an erasure request: twenty members, ten of them with a history of street lines. The member system sends their rows with name, phone, email, birth date, gender and street line blanked, on the day after the base period.
- Each model's `procedure.yaml` holds its erasure steps. The first step is the ordinary daily load, so what it leaves behind is the result of a first honest attempt.
- The verifier scans every string column of every table in the model's DuckDB file for the erased customers' PII values: the raw values in the landing and the cleaned values staging hands to the models. A value that also belongs to someone who did not ask (a common name, a shared street line) cannot be told apart, so it is skipped and counted. The scan runs before the procedure, to prove the values are there, and after each step. The expected count after the last step is zero. The scan is logical: it reads tables, not the bytes of the file.
- Metrics: tables touched, rows updated or deleted, time spent, whether a rebuild was needed.
- All main questions rerun against oracles computed on the anonymized landing. Orders stay, linked to an anonymous customer, so totals do not change.
- Purging the landing archive is a shared step, run before the procedure and reported separately.

G2 (post-mvp): the oracle for "the report as exported on date D" is the question run on landing restricted to `_load_date <= D`. Each model must reproduce it from its current state. Replaying landing is allowed, at its measured cost.

## 11. Workflow and fairness locks

### 11.1 Issues and PRs

- Work is issue-driven. An issue is a complete block of work (a problem to solve), kept as a local draft in `.drafts/issues/` (git-ignored), not a GitHub issue. Examples: a whole model with its question SQL, or a challenge with its data and all four solutions. Each PR therefore delivers something that runs end to end.
- Issues are done in order of their dependencies, one branch and one PR each. Inside a PR, commits stay small and logical so the diff can be reviewed commit by commit.
- The assistant designs, codes and tests on `main`'s working tree, then hands over the branch, commit and push commands plus a PR title and description, and stops. The repository owner runs those commands, opens, reviews and merges the PR. When the owner asks for the next issue, the assistant checks the previous PR is merged and updates `main`.
- Branch names, commit messages and PR text never mention issue numbers; the numbers exist only in the local drafts.
- Major modeling decisions are recorded as short ADRs in `docs/adr/`, shipped in the PR they belong to.

### 11.2 Fairness locks

Two moments must be locked so nobody can move the goalposts: the predictions, and the models before hidden questions and challenges. The lock is a file in the repository rather than a git tag, branch protection or plain history, because it needs no step after a merge, CI checks it automatically, anyone who clones the repo can run the same check, and any attempt to change a locked file shows up in the diff of `fairness-lock.json`.

- Two fairness locks are recorded in `fairness-lock.json` at the repo root, a SHA-256 per locked file:
  - `predictions`: `docs/predictions.md`, locked in the same PR that adds it.
  - `models-frozen`: `warehouse/models/`, `warehouse/macros/` and the main question SQL, locked in the freeze PR once every model is built. Challenges change models only through overlays in `challenges/`.
- A lock is created with `python -m museum.fairness lock <name> <paths>`. The CI job `fairness-guards` runs `python -m museum.fairness check` and fails if any locked file was changed, added or removed. Line endings are normalized before hashing, so Windows and Linux checkouts agree.
- No step is needed after a merge. Changing a locked file means changing `fairness-lock.json` in the same diff, where every reviewer sees it. Locks are never replaced after their PR is merged; if a locked file truly needs a fix, the fix and its reason go into a new file, and the findings mention it.

### 11.3 Model freeze

The freeze PR is merged before any challenge or hidden question. It:

1. Reviews every checklist in `docs/checklists/`: every row is `done`, `deviation` or `n/a`, and every deviation or `n/a` has a reason (tested).
2. Confirms `museum verify` passes 70 of 70 answers (Kimball 10, the other three models 20 each).
3. Records the lock: `python -m museum.fairness lock models-frozen warehouse/models warehouse/macros questions/q01_... questions/q10_...` (the ten main question folders by name, so `questions/hidden/` stays open for the hidden questions).

From then on the `fairness-guards` CI job fails on any change, addition or removal under those paths. Staging is frozen too, since it lives in `warehouse/models/`. A challenge changes a model only through its overlay in `challenges/`, and the overlay is what gets measured.

## 12. Fairness principles

The repository is only worth something if no model is built as a straw man. Each principle below states how it is enforced.

### 12.1 Follow the canon

- Review checklists, each item citing its source: [3nf](checklists/3nf.md) (Inmon, Building the Data Warehouse and the CIF), [kimball](checklists/kimball.md) (Kimball Toolkit 3rd ed.), [data_vault](checklists/data_vault.md) (Linstedt and Olschimke, DV 2.0) and [obt](checklists/obt.md) (practitioner and vendor guidance, since OBT has no single canon). How statuses work is in [checklists/README.md](checklists/README.md).
- Every model-building PR fills its checklist. Each deviation from the canon is written down with its reason.

### 12.2 No anticipation

Base models serve the base requirements, built the way a competent practitioner of that model would build them. A structure that only makes sense for a specific future challenge is not allowed, for example a separate phone table while the business still has one phone per customer. A derived column is allowed only if the model's checklist lists it as standard practice. Reviewers check this in every model PR.

### 12.3 Home turf

Each model claims strengths. Each claim is tied to a metric or challenge that can confirm or refute it, and each model has at least one home-turf challenge inside the MVP.

| Model | Claimed strengths | Measured by |
|---|---|---|
| `3nf` | Integrated single source of truth, low redundancy, flexible for unforeseen questions, new subject areas fit into the integrated model | Hidden questions on the core layer; N2.2 inventory; core storage; N1.2 phone numbers (post-mvp) |
| `kimball` | Simple and fast queries, as-was and as-is through SCD2, conformed dimensions for drill-across | Complexity and time of Q01 to Q10; N1.1 admin merger; N2.2 cost per cup (drill-across sales and inventory) |
| `data_vault` | New sources are additive, full load-date audit trail, PII handled by satellite split, parallel loading | N2.1 new source (additive share); G1 erasure; G2 reproduction (post-mvp) |
| `obt` | Fewest joins, fast scans on columnar engines, fewest models, friendly for BI and ML | Presentation-layer complexity and time; N2.3 high-volume event log |

### 12.4 Pre-registered predictions

`docs/predictions.md` records, before any metric code exists, which model is expected to win each metric and challenge, and why. It ships in the very first PR, together with this design and the checklists, so it exists before any data, model or metric code: once the benchmark harness runs, numbers are visible. The same PR records it in `fairness-lock.json`. `docs/findings.md` compares every prediction with the result and explains the misses.

### 12.5 Hidden questions

- Five hidden questions measure flexibility against questions nobody prepared for.
- Their categories are fixed now: (1) grouping by an attribute no main question uses, (2) time travel to an earlier state, (3) a new many-to-many path, (4) a question across two business processes, (5) an ad-hoc question at a grain no table is built for.
- They are written only after the `models-frozen` lock is merged, in their own issue that depends on the freeze issue.
- The repository owner writes the question texts, so the person who built the models does not pick questions that suit them. The assistant then writes oracles and SQL.
- Measured: answerable without changing the model or not, SQL complexity, and, if the model had to change, the same diff metrics as a challenge.
- They live in `questions/hidden/h01_...` to `h05_...`, in the same form as the main questions, with one answer file per layer that answers from the frozen model.
- Answerability is judged per layer, as correctness is: Kimball, and the core and the mart of the other three models, each get their own verdict.
- A layer that cannot answer without a model change gets no answer file there. The change is a challenge of group `hidden`, one per hidden question (`challenges/hidden_h0N/`, 10.1), whose solution holds the model change and the answer file, so its diff, procedure and correctness are measured like any challenge.
- `museum verify --hidden` checks the hidden answers; `museum bench` writes `hidden` (per question and layer: answerable, correct, complexity, and the hidden challenge if one was needed) and `museum report` writes `hidden.md`. The hidden questions never enter the main correctness, complexity or timing results.

### 12.6 Fair code measurement and equal effort

- Code is split into hand-written, framework and generated (section 9.5).
- Each model may use the tools typical of it (macro libraries for Data Vault, nested types for OBT).
- Tuning is limited and equal for all: choice of materialization and sort order at build time. No question-specific aggregates, no tuning that only one model receives.

### 12.7 Real costs, many dimensions, no total score

- Costs are measured as time, rows and lines, never as yes or no.
- No metric is combined with another into a single score.
- Findings are written per situation, for example: a three-person startup with two sources; an enterprise with thirty sources and five teams; an organization under strict personal data regulation. For each situation the findings say which model fits and which numbers support that.

### 12.8 Stated limitations

See section 15. The README invites pull requests from anyone who thinks a model was built poorly.

## 13. Tooling and commands

- Python 3.11+, uv, dbt-core 1.x with dbt-duckdb, DuckDB, Faker, numpy, pyarrow, sqlglot, pytest, ruff, matplotlib for charts.
- dbt v2 (Fusion) is not used yet: its DuckDB adapter is in beta and cannot load extensions.
- One dbt project in `warehouse/`. Staging is the main database, `data/<scale>/warehouse/staging.duckdb`; each model writes to its own attached file: `three_nf.duckdb` (the 3NF model, since a catalog name cannot start with a digit), `kimball.duckdb`, `data_vault.duckdb`, `obt.duckdb`. Storage is measured per file, and the question runner opens only the model under test, so a question cannot read another model's tables by accident. `museum build` runs dbt in a child process, which keeps the files unlocked for readers afterwards. See ADR-0005.
- No Docker for the main path. A reader runs everything right after `git clone`.

Commands (the CLI is the real entry point; the Makefile wraps it for convenience, since `make` is often missing on Windows):

| Command | Does |
|---|---|
| `uv run museum generate --scale small` | Generate landing data |
| `uv run museum build --model kimball` | Build one model (or all); the staging views are recreated first, so a model and its staging share the same `--as-of` date |
| `uv run museum verify` | Run every answer file of every question against its model and print a pass/fail matrix (`--model`, `--question` narrow it down; `--hidden` checks the hidden questions instead) |
| `uv run museum bench` | Run build, storage, code, complexity, timing and hidden metrics (`--model`, `--only build,timing`, `--days`) and write JSON to `data/<scale>/results/` |
| `uv run museum challenge run <id>` | Run one challenge on all models (`--all` runs every challenge, `--model` narrows it down) |
| `uv run museum challenge diff <id> <model>` | Print one model's logical diff for a challenge |
| `uv run museum report` | Turn the results JSON into markdown tables and charts next to it |
| `uv run museum all` (or `make all`) | Generate, build, verify, bench and report, in order. Challenges run apart, with `museum challenge run --all` before the report |

Every command that touches data takes `--scale small|medium|large` (default `small`). The Makefile also offers `make lint`, `make format` and `make test`.

Fairness locks use `uv run python -m museum.fairness lock <name> <paths>` and `uv run python -m museum.fairness check` (section 11.2).

CI (GitHub Actions) runs ruff, pytest, `museum all --scale small` (generate, build, verify, bench, report, with the results kept as a workflow artifact) and the fairness lock check.

## 14. Repository layout

```text
fairness-lock.json   SHA-256 of every locked file (section 11.2)
src/museum/          Python package: cli, fairness, generator/, oracle/, questions/, metrics/, challenges/, report/
warehouse/           dbt project
  models/staging/
  models/3nf/{core,mart}/
  models/kimball/
  models/data_vault/{raw_vault,business_vault,info_mart}/
  models/obt/{intermediate,presentation}/
  macros/common/
  macros/data_vault/
questions/           q01_... to q10_..., hidden/ after the freeze
challenges/          one folder per challenge
docs/                design.md, predictions.md, findings.md, checklists/, adr/
results/             generated JSON, markdown tables and charts
tests/
data/                git-ignored: landing parquet and DuckDB files per scale
.drafts/             git-ignored: issue and PR drafts
```

## 15. Decisions, limitations and risks

### 15.1 Decision records

| ADR | Decision | Ships with |
|---|---|---|
| 0001 | SCD2 built from staging versions with window functions, not dbt snapshots. Snapshots only record history by running every day, cannot be fully refreshed, and cannot load several versions of one key in a single run | Kimball dimensions |
| 0002 | Landing is an immutable archive; rebuilds are allowed and measured | Staging |
| 0003 | In-repo Data Vault macro library, since automate_dv and datavault4dbt do not support DuckDB | Data Vault macros |
| 0004 | OBT means one wide table per business process | OBT presentation |
| 0005 | One dbt project, one DuckDB file per model | Staging |
| 0006 | EDW entities hold stable attributes, changing ones go to effective-dated history tables dated by business time; hashed warehouse keys | 3NF core |

### 15.2 Limitations of the experiment

- Simulated data. Real data is messier in ways a generator cannot fully reproduce.
- Few sources. Data Vault and Inmon are designed for many sources and many teams; this setup understates their benefits.
- Columnar engine. DuckDB favors wide scans, which helps OBT. A row-store engine might rank models differently (Postgres comparison is post-mvp).
- Immutable landing. Lets any model rebuild cheaply from raw data, which weakens Data Vault's and Inmon's history-keeping advantage.
- One builder. All four models are built by the same person and assistant, and the main questions were written by the same side. Checklists, hidden questions written by someone else, and open invitations for PRs are the mitigations.

### 15.3 Risks

| Risk | Mitigation |
|---|---|
| Generator too slow at 30 million lines | numpy batches, parallel days, performance measured early in the generator issues |
| DuckDB runs out of memory on a laptop | Fixed `memory_limit`; the `large` profile can be scaled down and the chosen size is recorded |
| Oracle and models share an author | Oracle independent of staging, checked against the truth manifest |
| Challenge PRs look larger than the change | `museum challenge diff` shows the logical diff |
| dbt moving to v2 | Versions pinned in `uv.lock`; upgrade is a separate issue |
| Scope creep | Any new work becomes its own issue draft |
