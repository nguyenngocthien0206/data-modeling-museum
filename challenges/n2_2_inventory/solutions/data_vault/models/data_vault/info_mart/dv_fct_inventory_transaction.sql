-- Stock movements at the finest grain: goods receipts, recipe use of completed order lines
-- (the business vault bridge) and waste, each valued from the computed cost satellite: a
-- receipt at its purchase cost, a use or a waste at the moving average in effect at that
-- moment. Same shape as the Kimball star's inventory fact.
{{ config(alias='fct_inventory_transaction') }}

with receipts as (
    select l.goods_receipt_hk, l.store_hk, l.ingredient_hk, s.received_at, s.quantity, s.unit_cost
    from {{ ref('link_goods_receipt') }} as l
    inner join {{ ref('sat_goods_receipt') }} as s on s.goods_receipt_hk = l.goods_receipt_hk
    qualify row_number() over (partition by s.goods_receipt_hk order by s.load_date desc) = 1
),

waste as (
    select l.waste_hk, l.store_hk, l.ingredient_hk, l.waste_id, s.wasted_at, s.quantity
    from {{ ref('link_waste') }} as l
    inner join {{ ref('sat_waste') }} as s on s.waste_hk = l.waste_hk
    qualify row_number() over (partition by s.waste_hk order by s.load_date desc) = 1
),

movements as (
    select
        'receipt' as movement_type,
        r.received_at as moved_at,
        r.store_hk,
        r.ingredient_hk,
        cast(null as bigint) as product_id,
        cast(null as bigint) as order_id,
        cast(null as integer) as line_no,
        hr.goods_receipt_id,
        cast(null as bigint) as waste_id,
        r.quantity,
        cast(r.unit_cost as decimal(18, 4)) as unit_cost
    from receipts as r
    inner join {{ ref('hub_goods_receipt') }} as hr on hr.goods_receipt_hk = r.goods_receipt_hk
    union all
    select
        'sale', u.ordered_at, u.store_hk, u.ingredient_hk, hp.product_id, ho.order_id, ol.line_no,
        null, null, u.quantity, coalesce(c.average_cost, 0)
    from {{ ref('bridge_ingredient_use') }} as u
    inner join {{ ref('link_order_line') }} as ol on ol.order_line_hk = u.order_line_hk
    inner join {{ ref('hub_order') }} as ho on ho.order_hk = ol.order_hk
    inner join {{ ref('hub_product') }} as hp on hp.product_hk = u.product_hk
    asof left join {{ ref('csat_ingredient_cost') }} as c
        on c.store_hk = u.store_hk
        and c.ingredient_hk = u.ingredient_hk
        and u.ordered_at >= c.valid_from
    union all
    select
        'waste', w.wasted_at, w.store_hk, w.ingredient_hk, null, null, null,
        null, w.waste_id, w.quantity, coalesce(c.average_cost, 0)
    from waste as w
    asof left join {{ ref('csat_ingredient_cost') }} as c
        on c.store_hk = w.store_hk
        and c.ingredient_hk = w.ingredient_hk
        and w.wasted_at >= c.valid_from
)

select
    m.movement_type,
    cast(strftime(m.moved_at, '%Y%m%d') as integer) as date_key,
    m.moved_at,
    s.store_key,
    hi.ingredient_id * 1000 as ingredient_key,
    coalesce(p.product_key, -1) as product_key,
    hs.store_id,
    hi.ingredient_id,
    m.product_id,
    m.order_id,
    m.line_no,
    m.goods_receipt_id,
    m.waste_id,
    m.quantity,
    m.unit_cost,
    m.quantity * m.unit_cost as cost_amount
from movements as m
inner join {{ ref('hub_store') }} as hs on hs.store_hk = m.store_hk
inner join {{ ref('hub_ingredient') }} as hi on hi.ingredient_hk = m.ingredient_hk
asof left join {{ ref('dv_dim_store') }} as s
    on s.store_id = hs.store_id and m.moved_at >= s.valid_from
asof left join {{ ref('dv_dim_product') }} as p
    on p.product_id = m.product_id and m.moved_at >= p.valid_from
