# 3NF solution

- Inventory is a new subject area, and it fits the EDW next to sales: `ingredient`,
  `recipe` (one row per product, ingredient and effective date), `goods_receipt` (every
  landed version, so a supplier's correction keeps the original), `stock_count` and
  `waste`. They reference the existing integrated store and product keys. Nothing
  existing changes.
- The EDW keeps atomic records only. The moving average cost is derived data, so it is not
  stored in the core:
  - the mart derives it once, in `fct_inventory_transaction`;
  - a question on the core has to derive it itself.
  That is why the core answers are the longest of all four models (i01 is about 210 lines
  with 20 joins). Storing the valuation in the core would shorten them, at the price of
  derived data in the EDW.
- The mart gets the same tables as the Kimball star (`dim_ingredient`, `bridge_recipe`,
  `fct_inventory_transaction`, `fct_stock_count`), fed from the EDW. Its answers are the
  Kimball ones.
