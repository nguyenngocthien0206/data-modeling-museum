# Kimball solution

- `dim_geography` stays the one place that knows geography. A ward version now takes its
  province from its district (old wards) or directly (new wards), and every row carries both
  boundary hierarchies: the province before and after the merger, from the government
  mapping. These are type 3 style attributes: the hierarchy, not the ward, changed.
- `dim_store` flattens the two new attributes. It is incremental, so it is rebuilt once
  with `--full-refresh`; its keys are deterministic, so the facts are untouched.
- History is preserved by type 2: orders before the merger still point to store versions in
  old wards, and members' as-was provinces are unchanged (c03).
- The `not_null` test on `district_name` is replaced by a description: wards without a
  district are now valid.
