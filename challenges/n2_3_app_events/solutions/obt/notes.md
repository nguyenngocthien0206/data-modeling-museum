# OBT solution

- The app is a new business process, so it gets its own wide table (ADR-0004):
  `obt_app_events`, one row per tap. Every row carries its session (funnel counts, the
  stitched member, the order and whether it was completed), its store and its product.
  `is_session_first_event` marks one row per session for session-level counts, and
  `bought_in_session` answers on each add whether the session's completed order holds the
  product.
- Two building blocks feed it, both at session or device grain, so the intermediate layer
  does not keep a second copy of the event log:
  - `int_app_sessions`: funnel counts, the products added and the order, incremental by
    session;
  - `int_device_owners`: the member of each device's earliest logged-in event.
- The wide table is incremental by session. A session is rewritten when one of its events
  lands, when its device gets an owner, when its order changes, or when its store or a
  product it touched gets a new version, because the as-is columns move.
- Nothing in `obt_sales` changes. The cart questions need the order lines only to check
  that a product was bought, which is done once in the load.
