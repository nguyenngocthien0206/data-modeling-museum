-- Delivery sales at order line grain, from the partner app: a second fact for the same
-- business process, with the conformed date, store, product and channel dimensions, so any
-- question can drill across POS and delivery. Partner orders carry no promotions, so net
-- equals gross. Final version of every partner order and line (a cancellation replaces it).
{{ config(materialized='incremental', unique_key='partner_order_id', incremental_strategy='delete+insert') }}

with changed as (
    {{ kimball_changed_keys(['stg_partner_order__versions', 'stg_partner_order_line__versions'], 'partner_order_id') }}
)

select
    l.partner_order_id,
    l.line_no,
    cast(strftime(o.ordered_at, '%Y%m%d') as integer) as date_key,
    o.ordered_at,
    s.store_key,
    c.delivery_customer_key,
    p.product_key,
    ch.channel_key,
    o.store_id,
    c.customer_id,
    o.partner_customer_id,
    p.product_id,
    o.status as order_status,
    l.quantity,
    l.unit_price,
    l.line_amount as gross_amount,
    l.line_amount as net_amount,
    greatest(o._load_date, l._load_date) as _load_date
from {{ ref('stg_partner_order_line') }} as l
inner join {{ ref('stg_partner_order') }} as o on o.partner_order_id = l.partner_order_id
inner join {{ ref('dim_delivery_customer') }} as c on c.partner_customer_id = o.partner_customer_id
inner join {{ ref('dim_channel') }} as ch on ch.channel_code = 'delivery'
asof left join {{ ref('dim_store') }} as s
    on s.store_id = o.store_id and o.ordered_at >= s.valid_from
asof left join (
    select d.*, sku_map.sku as product_sku
    from {{ ref('dim_product') }} as d
    inner join {{ ref('stg_product') }} as sku_map on sku_map.product_id = d.product_id
) as p on p.product_sku = l.sku and o.ordered_at >= p.valid_from
where l.partner_order_id in (select partner_order_id from changed)
