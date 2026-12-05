# OBT solution

- H03 places each member where they lived at the end of the quarter. `obt_sales` holds
  the province at each order (as-was) and now (as-is), the two points in time the main
  questions asked for. A member who moved after their last order of a quarter, but before
  it ended, would be put in the wrong province. On small, that shortcut (the province at
  the member's last order of the quarter) gets 22 values wrong.
- The many-to-many part needs no change: distinct stores per member and quarter come
  straight from `obt_sales`.
- The building block `int_customer_versions` has the history, so the intermediate layer
  answers without a change. The presentation layer does not expose it.
- The change is one new table, `obt_members`, at member version grain: tier and address
  geography per version. It leaves personal attributes out, which the erasure challenge
  showed to be the cheapest place for them.
- The answer is no longer join-free: sales rows meet the member version in effect at the
  quarter end. Column pairs (as-was, as-is) cover the points in time a table was designed
  for; any other point in time needs the history itself.
