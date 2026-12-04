-- Every landed version of `goods_receipt`, typed and cleaned. One row per key per extract.
select
    cast(goods_receipt_id as bigint) as goods_receipt_id,
    cast(store_id as bigint) as store_id,
    cast(ingredient_id as bigint) as ingredient_id,
    cast(received_at as timestamp) as received_at,
    cast(quantity as integer) as quantity,
    cast(unit_cost as decimal(12, 2)) as unit_cost,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at,
    cast(_load_date as date) as _load_date
from {{ landed('goods_receipt') }}
