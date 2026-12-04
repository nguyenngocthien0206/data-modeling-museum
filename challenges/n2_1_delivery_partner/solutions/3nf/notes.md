# 3NF solution

- Integration happens in the EDW, once. `customer` now holds every customer of the chain:
  members, plus partner customers whose normalized phone is not a member's.
  `customer_source_xref` records which customer each source's id is. A partner customer with
  a member's phone resolves to the member, whose profile wins.
- Partner orders and lines are new transaction tables with every landed version, like the
  POS ones. They reference integrated keys (customer, store, channel). Products are
  resolved from the partner's SKU to the EDW product key.
- `sales_order` stays POS only, so the main questions are untouched. A single integrated
  order table would have needed a source column and a filter in every existing question.
- The mart gets the same two tables as the Kimball star (`dim_delivery_customer`,
  `fct_delivery_line`), built from the EDW. Its channel keys are EDW keys, which are stable
  by construction, so the new channel shifts nothing.
