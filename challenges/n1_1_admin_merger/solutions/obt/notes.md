# OBT solution

- A new building block, `int_ward_boundaries`, gives every ward its province and its
  province under the boundaries before and after the merger. Store and member versions use
  it instead of joining district and province themselves.
- `obt_sales` gains four columns for the store's province under each boundary. New columns
  on an incremental wide table mean rewriting every row once (`--full-refresh`).
- The store's location is a stable attribute here (newest version), so after the merger
  `store_province_code` is the new province for all history. The boundary columns make both
  views explicit; because the mapping only merges wards, the old province stays derivable.
- The merger gives every store and member a new version, so the next incremental run would
  rewrite every order and every shift anyway: as-is columns move.
