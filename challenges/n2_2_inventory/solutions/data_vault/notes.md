# Data Vault solution

- The raw vault only grows, and every new structure is one macro call:
  - two hubs: ingredient and goods receipt;
  - four links: a recipe row (product and ingredient, effective date as dependent child),
    a goods receipt (store and ingredient), a stock count (counted_at as dependent child)
    and a waste record (waste_id as dependent child);
  - five satellites, one per hub or link.
  Nothing existing changes. A supplier's unit cost correction is a new satellite row, so
  the original cost stays auditable.
- Applying recipes and valuing stock are business rules, so they live in the business vault:
  - `bridge_ingredient_use` walks each completed order line to the recipe in effect on the
    day of the sale;
  - `csat_ingredient_cost` is a computed satellite with the moving average per store and
    ingredient, one row per receipt, valid until the next.
  Both are rebuilt in full on every run, because each average depends on all the earlier
  ones.
- Core answers read the business vault, so they stay well below the 3NF core answers.
- The information mart gets the same tables as the Kimball star. Its answers are the
  Kimball ones.
