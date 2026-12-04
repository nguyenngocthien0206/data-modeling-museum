# Data Vault solution

- Raw vault, each structure one macro call:
  - two hubs, `hub_app_device` and `hub_app_session`;
  - `link_app_session` (session, device, store) and `link_app_session_customer` (only
    logged-in sessions have a row);
  - `link_app_event`, a non-historized link with event_id as dependent child, and its
    satellite `sat_app_event`;
  - `link_app_event_product` and `link_app_event_order`, also with event_id as dependent
    child. An event is not a business key, so it gets no hub.
- The app stream has no `updated_at`: an event never changes. The shared staging gives the
  time the app received it as `updated_at`, so the satellite macro works unchanged.
- Stitching and sessionizing are business rules, so they sit in the business vault:
  - `bv_device_owner`, a computed link from a device to the member of its earliest
    logged-in event;
  - `bridge_app_session`, one row per session with its device, store, logged-in member,
    stitched member, funnel counts and order.
  Both are rebuilt on every run: a late event or a new owner moves old sessions.
- The information mart gets the Kimball tables, built from the bridge. The facts are
  incremental on the bridge's load date.
- Thirteen new tables for one event stream. The raw vault stores the event key three times
  (event link, product link, order link) and the satellite once more, which is what the
  storage numbers show.
