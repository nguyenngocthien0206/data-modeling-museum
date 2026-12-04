-- Every landed version of `recipe`, typed and cleaned. One row per key per extract.
select
    cast(product_id as bigint) as product_id,
    cast(ingredient_id as bigint) as ingredient_id,
    cast(effective_from as date) as effective_from,
    cast(quantity as integer) as quantity,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at,
    cast(_load_date as date) as _load_date
from {{ landed('recipe') }}
