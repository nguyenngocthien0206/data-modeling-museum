# Data Vault solution

- Additive only in the raw vault: a new satellite `sat_ward_province` for the column wards
  gained, and a new link `link_ward_mapping` (old ward, new ward) with `sat_ward_mapping`
  for the effective date. `sat_ward` keeps its payload; changing it would change the hash
  diff of every existing row.
- Store and member moves to the new wards need no change: the effectivity satellites record
  the new links as active and the old ones as inactive, at the business time of the merger.
- The information mart derives both boundary hierarchies in `dim_store`, and members'
  provinces for new wards in `dim_customer`. Nothing in the vault is rebuilt; one ordinary
  run loads the new structures from the full history and the new days.
