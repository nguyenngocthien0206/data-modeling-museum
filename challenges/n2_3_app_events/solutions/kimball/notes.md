# Kimball solution

- The app is a new business process, so it gets its own facts on the conformed store,
  customer, product and date dimensions:
  - `fct_app_event`, a transaction fact at the finest grain, one row per tap. Event type and
    session id are degenerate dimensions;
  - `fct_app_session`, one row per session: its funnel steps, the order its
    checkout became and when.
  The Toolkit's clickstream chapter names exactly this pair: a page event fact and a
  session fact.
- `dim_app_device` is a type 1 dimension. It carries the stitched owner: the member of the
  device's earliest logged-in event. A device gets an owner on any day, so it is rebuilt in
  full on every run; it is small.
- Both facts are incremental on their own keys. A late-synced event lands on a later day and
  is simply inserted then; its session is rewritten.
- Whether an order was completed is drilled across from `fct_sales_line` on the order id.
  The session fact does not copy the status, because the sales fact owns it.
- No existing model changes; one ordinary run builds the new tables and loads the new days.
