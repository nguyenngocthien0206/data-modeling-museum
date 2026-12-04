# Data Vault solution

- Personal data sits in its own satellite, `sat_customer_pii`, as the home-turf claim says.
  The information mart's `dim_customer` copies it, history included.
- The ordinary load does not erase anything. The satellite is insert-only, so it only adds
  the blanked version; every older row still holds the member's data. This is the only
  model where the first honest attempt leaves personal data behind.
- A macro (`dv_erase_personal_data`, run with `dbt run-operation`) blanks the older rows in
  place and gives them the hash diff of the blanked version, because a hash of a phone
  number can be guessed back. That is the one exception to insert-only, written down here.
- The rows are updated, not deleted. `pit_customer` points to each of them and the mart joins
  through those pointers. Deleting them would drop dimension versions and move the keys the
  facts point to, so the facts would need a rebuild too.
- Then the mart's `dim_customer` is rebuilt. Three steps, one satellite and one dimension
  touched: the isolation works, but it does not make the erasure automatic.
