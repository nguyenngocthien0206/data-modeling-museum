# OBT solution

- The wide tables hold no personal data: `obt_sales` carries the member's id, tier and ward,
  not their name or contact details. Only the building block `int_customer_versions`
  holds the street line history.
- The ordinary daily load is enough. `int_customer_versions` is a table rebuilt from staging
  on every run, and staging reads the purged landing.
- No overlay. The wide table was built from the questions, and no question needs a name or
  a phone number, so none was copied onto the sales rows.
