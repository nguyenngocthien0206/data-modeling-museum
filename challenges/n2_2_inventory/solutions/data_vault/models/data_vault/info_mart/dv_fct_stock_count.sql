-- Stock counts, a weekly periodic snapshot, from the stock count link and its satellite.
{{ config(alias='fct_stock_count') }}

with counts as (
    select l.store_hk, l.ingredient_hk, l.counted_at, s.counted_quantity
    from {{ ref('link_stock_count') }} as l
    inner join {{ ref('sat_stock_count') }} as s on s.stock_count_hk = l.stock_count_hk
    qualify row_number() over (partition by s.stock_count_hk order by s.load_date desc) = 1
)

select
    cast(strftime(c.counted_at, '%Y%m%d') as integer) as date_key,
    c.counted_at,
    d.store_key,
    hi.ingredient_id * 1000 as ingredient_key,
    hs.store_id,
    hi.ingredient_id,
    c.counted_quantity
from counts as c
inner join {{ ref('hub_store') }} as hs on hs.store_hk = c.store_hk
inner join {{ ref('hub_ingredient') }} as hi on hi.ingredient_hk = c.ingredient_hk
asof left join {{ ref('dv_dim_store') }} as d
    on d.store_id = hs.store_id and c.counted_at >= d.valid_from
