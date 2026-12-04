-- Every landed version of `admin_unit_mapping`, typed and cleaned. One row per key per extract.
select
    {{ clean_code('old_ward_code') }} as old_ward_code,
    {{ clean_code('new_ward_code') }} as new_ward_code,
    cast(effective_date as date) as effective_date,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at,
    cast(_load_date as date) as _load_date
from {{ landed('admin_unit_mapping') }}
