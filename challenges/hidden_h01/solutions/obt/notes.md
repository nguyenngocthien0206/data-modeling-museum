# OBT solution

- H01 groups by product category, keyed on the source category id like every other key
  in the questions. The OBT model copied only the category name: no main question needed
  the id, and a wide table carries what its questions need. So neither the building
  block `int_product_versions` nor `obt_sales` could answer.
- The change is one column in each, `category_id`. It never changes in the base data, so
  it appears once (ADR-0004), next to the name.
- The price: adding a column to an incremental table means a full refresh of
  `obt_sales`, every row of it, for a column that is the same for every line of a
  product.
- The answers spread the order discount again before rounding, as the other models do:
  the stored `discount_amount` is already rounded to whole VND per line.
