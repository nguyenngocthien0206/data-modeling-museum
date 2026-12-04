-- Stock counts, a periodic snapshot: the counted quantity of every ingredient in every
-- store, every Sunday after closing.
select
    cast(strftime(c.counted_at, '%Y%m%d') as integer) as date_key,
    c.counted_at,
    s.store_key,
    i.ingredient_key,
    c.store_id,
    c.ingredient_id,
    c.counted_quantity
from {{ ref('stg_stock_count') }} as c
asof left join {{ ref('dim_store') }} as s
    on s.store_id = c.store_id and c.counted_at >= s.valid_from
inner join {{ ref('dim_ingredient') }} as i on i.ingredient_id = c.ingredient_id
