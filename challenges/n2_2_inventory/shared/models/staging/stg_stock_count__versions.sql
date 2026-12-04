-- Every landed version of `stock_count`, typed and cleaned. One row per key per extract.
select
    cast(store_id as bigint) as store_id,
    cast(ingredient_id as bigint) as ingredient_id,
    cast(counted_at as timestamp) as counted_at,
    cast(counted_quantity as integer) as counted_quantity,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at,
    cast(_load_date as date) as _load_date
from {{ landed('stock_count') }}
