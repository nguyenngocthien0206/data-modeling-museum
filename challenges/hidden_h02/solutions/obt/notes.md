# OBT solution

- H02 counts employees on a day, not shifts. `obt_shifts` knows an employee only through
  the shifts they worked, with the home store at each shift start, and carries no hiring
  or termination date. An employee without a shift around a quarter end, or whose home
  store changed after their last shift, cannot be placed from it.
- The building block `int_employee_versions` has everything, so the intermediate layer
  answers without a change. The presentation layer does not expose it.
- The change is one new wide table, `obt_staff`, at employee version grain: role and home
  store per version, the home store's province on the row, and the termination date as
  it stands now. ADR-0004 allows a further table if it is counted; this is the second one
  the challenges have added, after `obt_inventory`.
- The stores side needs no change: `obt_sales` carries each store's opening date and its
  current closing date, as Q09 already used. The limit is the same as there: a store with
  no sale at all would be invisible.
- A roster is not a business process, so the table bends the one-table-per-process rule.
  A headcount question asks for people on a day, and no process table has that grain.
