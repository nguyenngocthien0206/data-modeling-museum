# OBT solution

- Delivery orders are the same business process as POS sales, so, following ADR-0004 (one
  wide table per process), they become rows of `obt_sales`. Three columns are new:
  - `sales_source`;
  - `order_ref`, a text key, because partner order ids are not numbers;
  - `partner_customer_id`, plus `customer_name_current` (the member system's name wins).
- The key and shape changed, so `obt_sales` is rewritten once (`--full-refresh`).
- Two new building blocks: `int_partner_customers` resolves identity by normalized phone,
  and `int_partner_order_lines` brings the current partner lines with their product (from
  the SKU) and resolved customer.
- The main questions keep their point-of-sale meaning, so six answers on `obt_sales` had to
  filter `sales_source = 'pos'` (Q01, Q02, Q04, Q05, Q08, Q09). Four stay correct without a
  change, for reasons that are easy to break:
  - Q03: partner orders carry no promotions;
  - Q07: they have no cashier;
  - Q10: pairs join on `order_id`, which is null on partner rows;
  - Q06: no price change falls in their windows.
  A team would add the filter everywhere; here only the answers that were wrong are changed.
- d03 (all partner customers, ordering or not) cannot be answered from the wide tables:
  `obt_sales` only knows customers who ordered. Its presentation answer reads the
  intermediate building block.
