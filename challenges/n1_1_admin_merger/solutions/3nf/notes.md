# 3NF solution

- The EDW gains one table, `admin_unit_mapping`, and `geo_ward` gains `province_key`: a ward
  belongs to a district (old wards) or to a province (new wards). Both are integration work
  done once in the core.
- Store and member addresses need no change in the model: the new address versions are new
  records in `customer_address_history`, and the store entity takes the new ward.
- The store's ward is a stable attribute in this EDW (no store location history), so after
  the merger every store points to its new ward. The old province is still derivable
  because the mapping only merges wards: every new ward lies in one old province. A real
  split would have needed a store location history; that gap is now visible.
- The mart derives both boundary hierarchies in `dim_store`; nothing incremental changes
  shape, so one ordinary run loads everything.
