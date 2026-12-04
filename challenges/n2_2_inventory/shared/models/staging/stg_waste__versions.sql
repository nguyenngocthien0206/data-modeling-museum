-- Every landed version of `waste`, typed and cleaned. One row per key per extract.
select
    cast(waste_id as bigint) as waste_id,
    cast(store_id as bigint) as store_id,
    cast(ingredient_id as bigint) as ingredient_id,
    cast(wasted_at as timestamp) as wasted_at,
    cast(quantity as integer) as quantity,
    {{ clean_code('reason') }} as reason,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at,
    cast(_load_date as date) as _load_date
from {{ landed('waste') }}
