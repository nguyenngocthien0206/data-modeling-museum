-- Stock counts, a weekly periodic snapshot, from the EDW.
{{ config(alias='fct_stock_count') }}

select
    cast(strftime(c.counted_at, '%Y%m%d') as integer) as date_key,
    c.counted_at,
    d.store_key,
    i.ingredient_id * 1000 as ingredient_key,
    s.store_id,
    i.ingredient_id,
    c.counted_quantity
from {{ ref('stock_count') }} as c
inner join {{ ref('store') }} as s on s.store_key = c.store_key
inner join {{ ref('ingredient') }} as i on i.ingredient_key = c.ingredient_key
asof left join {{ ref('nf_dim_store') }} as d
    on d.store_id = s.store_id and c.counted_at >= d.valid_from
