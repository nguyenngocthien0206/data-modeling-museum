# 3NF solution

- A new subject area in the EDW, on the existing integrated keys: `app_device`,
  `app_session` (device, store and logged-in member) and `app_event` (what happened, with
  its product and the order a checkout became). Every event is kept with its received time.
- Each fact is stored once: a session's store and member live on the session, not on its
  events. Funnel counts are not stored, because they derive from the events.
- The device owner is derived data, but it is one row per device and every consumer needs
  the same rule, so `app_device` keeps it. That is a small step away from purity, written
  down here.
- The data mart gets the Kimball tables (`dim_app_device`, `fct_app_event`,
  `fct_app_session`), built from the EDW. The mart answers are the Kimball answers.
- The core answers recount the funnel from the events every time. That is why they are
  longer than the mart answers, with more joins.
