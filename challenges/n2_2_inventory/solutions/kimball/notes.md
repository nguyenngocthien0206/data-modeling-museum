# Kimball solution

- Inventory is a new business process, so it gets its own facts on the conformed store,
  product and date dimensions:
  - `fct_inventory_transaction`, a transaction fact at movement grain: goods receipts,
    waste, and one row per ingredient used by each completed order line;
  - `fct_stock_count`, a weekly periodic snapshot.
  The Toolkit's inventory chapter names exactly these two.
- `dim_ingredient` is a type 1 dimension. `bridge_recipe` is a time-variant bridge from the
  product's durable id to its ingredients. It hangs off the durable id because a recipe does
  not change when the price does, and a price change opens a new `dim_product` row.
- Valuation is ETL work. Every movement carries its unit cost: the purchase cost for a
  receipt, the moving average at that moment for a use or a waste. Cost of goods is then a
  plain sum.
- The average at a receipt depends on every earlier movement and count, so a late sale or a
  corrected receipt moves every later average. The fact is therefore rebuilt in full on
  every run, with one recursive CTE.
- Cost per cup and gross margin drill across: cups or net revenue from `fct_sales_line`,
  cost from the inventory fact. Each side is summed on the conformed dimensions, then the
  two are joined.
- No existing model changes; one ordinary run builds the new tables and loads the new days.
