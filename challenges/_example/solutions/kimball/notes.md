# Kimball solution

A derived attribute on `dim_product`, computed from each version's own list price, so it
follows the dimension's type 2 history. The dimension is rebuilt once with `--full-refresh`,
because an incremental model does not add a column by itself; the facts are untouched.
