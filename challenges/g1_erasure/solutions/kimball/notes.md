# Kimball solution

- Personal attributes (name, phone, email, birth date, gender) are type 1 on
  `dim_customer`: the latest value sits on every row of the member. The street line is
  type 2, so older rows hold older addresses.
- The ordinary daily load is enough. `dim_customer` is incremental by member: when a member
  changes, all their versions are rebuilt from staging. Staging reads the purged landing,
  so every version comes back blank, history included.
- Version keys do not move here. The purge blanks the street line in every version, but
  for the twenty members every street change came with a ward change, which is type 2 too,
  so no two versions merge and the facts keep pointing to the right rows. That is luck, not
  design: on small, 2 of 180 street changes keep the ward. For such a member the blanked
  versions would merge, the version keys would move, and the facts would need a rebuild.
- No overlay. The erasure costs nothing beyond the load, because the archive was purged
  first.
