# 3NF solution

- Personal attributes live on `customer`, one row per member, and the street line in
  `customer_address_history`. The mart's `dim_customer` copies both.
- The ordinary daily load is enough. `customer` is rebuilt from staging on every run, and
  the address history is rebuilt for every member who changed, from staging. Staging reads
  the purged landing, so the history comes back blank. The mart dimension is a table and is
  rebuilt from the EDW.
- No overlay. The EDW keeps each fact once, so there is one table per kind of personal
  data, plus the mart that is rebuilt anyway.
