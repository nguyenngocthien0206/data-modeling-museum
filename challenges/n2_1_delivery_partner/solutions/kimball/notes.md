# Kimball solution

- Delivery orders are the same business process as POS sales, at the same grain, but from a
  system with its own customers and no promotions. They get their own fact table,
  `fct_delivery_line`, sharing the conformed date, store, product and channel dimensions,
  so every question can drill across both facts. Merging them into `fct_sales_line` would
  have changed what every existing report reads.
- `dim_delivery_customer` conforms partner customers to members: the normalized phone gives
  the member's durable id, and the member system's name and email win.
- The new channel arrives in the source's channel table, so `dim_channel` picks it up. The
  challenge exposed a latent bug: the frozen `dim_channel` numbered channels alphabetically,
  so `delivery` shifted the keys of `dine_in` and `takeaway` while old fact rows kept the
  old keys (Q08 and d01 went wrong). Keys now follow the order in which channels appear in
  the source, so a new channel takes the next key and no fact needs a backfill.
- Products are matched by SKU to the product version in effect at the order time.
- No existing model changes; one ordinary run builds the new tables and loads the new days.
