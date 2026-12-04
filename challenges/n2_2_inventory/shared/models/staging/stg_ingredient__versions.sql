-- Every landed version of `ingredient`, typed and cleaned. One row per key per extract.
select
    cast(ingredient_id as bigint) as ingredient_id,
    {{ clean_text('ingredient_name') }} as ingredient_name,
    {{ clean_code('unit') }} as unit,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at,
    cast(_load_date as date) as _load_date
from {{ landed('ingredient') }}
