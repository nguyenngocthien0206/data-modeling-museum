# ADR-0004: One wide table per business process

Status: accepted, 2026-12-02

## Context

"One Big Table" has no canonical book. In practice it means anything from a single table for the whole company to a wide table per dashboard. The comparison needs one definition that a practitioner would recognize and that cannot quietly turn into an aggregate per question (design 12.6).

The source has two business processes at different grains: sales (order lines, with promotions per order) and work (shifts). Putting both in one table would mean either a union of unrelated rows or a cross join of lines and shifts.

## Decision

- **One wide table per business process**, at the process's atomic grain: `obt_sales` at order line grain and `obt_shifts` at shift grain. Any further table is recorded in the checklist and counted.
- **Everything a question needs is on the row.** Store, member, product and cashier attributes are copied into each line.
- **History as explicit column pairs.** Each changing attribute appears twice: `_at_order` (or `_at_shift`) for the version in effect at the event time, and `_current` for the newest version. Attributes that never change in the base data appear once.
- **Many-to-many as a nested list.** The promotions of an order are a `LIST<STRUCT<promotion_id, promo_code, discount_amount>>` on each line, so lines never fan out per promotion.
- **Order-level measures cannot double count.**
  - The order discount is allocated to lines (largest remainder), so `net_amount` adds up exactly.
  - `is_order_first_line` marks one line per order, so order-level values in the list are unnested once.
  - Both rules are tested.
- **Built from an intermediate layer, never from raw data.** It holds version histories (member, product, store, employee), corrected order lines, promotions per order and corrected shifts.
- **Incremental rewrites follow the as-is columns.** An order is rewritten when the order changes, and also when its member, product, store or cashier gets a new version. A tier change therefore rewrites every line that member ever bought, and a price change rewrites every line of that product.

## Alternatives considered

- **A single table for both processes.** Rejected. It mixes grains, and every query would have to filter out the other process's rows.
- **Promotions as extra rows (one line per promotion).** Rejected. It multiplies line measures and breaks every revenue sum; the nested list is what BigQuery's guidance recommends for one-to-many context.
- **As-was only, joining a current-state table for as-is.** Rejected. It brings back the joins the model exists to avoid.
- **A separate price history table for Q06.** Not needed. Each row carries the price version in effect: its price, since when, and the price it replaced. The price changes are therefore the distinct versions seen on sales rows. The limit is stated honestly: a price version that never sold would be invisible.

## Consequences

- The main questions need no joins on `obt_sales`, except the drill-across in Q07 and the self-join in Q10.
- The daily load is the most write-heavy of the four models: the as-is columns make upstream changes touch old rows. This is measured as rows changed per day, not assumed (O10, O11).
- The table is wide (about 50 columns), and its meaning depends on documentation. Every column's description states whether it is as-was, as-is or stable (O09).
