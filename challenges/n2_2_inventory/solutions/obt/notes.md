# OBT solution

- Stock keeping is a new business process, so it gets its own wide table (ADR-0004):
  `obt_inventory`, one row per stock event (receipt, recipe use of an order line, waste,
  count). Store, ingredient and product attributes sit on the row, and every movement
  carries its unit cost and cost amount. This is the one new wide table.
- Cost of goods is a measure of a sale, so `obt_sales` gets a `cost_of_goods` column.
  Cost per cup and gross margin then need no join at all. The price:
  - adding a column to an incremental table means a full refresh;
  - the incremental rule grows: any new stock event rewrites every order of that store
    from the event on, because it can move every later average.
  The main questions read named columns, so none of them had to change.
- Two building blocks feed both tables. `int_stock_events` holds every event of every
  store, including recipe use per order line through the recipe in effect on the day.
  `int_ingredient_costs` holds the moving average per receipt, rebuilt in full with one
  recursive CTE.
- Shrinkage (i02) reads `obt_inventory` alone, with one self-join: the last count against
  every movement before it.
