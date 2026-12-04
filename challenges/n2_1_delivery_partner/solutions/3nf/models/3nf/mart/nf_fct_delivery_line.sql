-- Delivery sales at order line grain, from the EDW's partner orders (current versions), with
-- the mart's conformed date, store, product and channel dimensions.
{{ config(
    alias='fct_delivery_line',
    materialized='incremental',
    unique_key='partner_order_id',
    incremental_strategy='delete+insert'
) }}

with changed as (
    select order_key from {{ ref('partner_order') }}
    {%- if is_incremental() %}
    where load_date > (select coalesce(max(_load_date), date '1900-01-01') from {{ this }})
    {%- endif %}
    union
    select order_key from {{ ref('partner_order_line') }}
    {%- if is_incremental() %}
    where load_date > (select coalesce(max(_load_date), date '1900-01-01') from {{ this }})
    {%- endif %}
)

select
    o.partner_order_id,
    l.line_no,
    cast(strftime(o.ordered_at, '%Y%m%d') as integer) as date_key,
    o.ordered_at,
    s.store_key,
    c.delivery_customer_key,
    p.product_key,
    ch.channel_key,
    st.store_id,
    c.customer_id,
    c.partner_customer_id,
    pr.product_id,
    o.status as order_status,
    l.quantity,
    l.unit_price,
    l.line_amount as gross_amount,
    l.line_amount as net_amount,
    greatest(o.load_date, l.load_date) as _load_date
from {{ ref('partner_order') }} as o
inner join {{ ref('partner_order_line') }} as l on l.order_key = o.order_key and l.is_current
inner join {{ ref('store') }} as st on st.store_key = o.store_key
inner join {{ ref('product') }} as pr on pr.product_key = l.product_key
inner join {{ ref('nf_dim_delivery_customer') }} as c
    on c.partner_customer_id = o.partner_customer_id
inner join {{ ref('nf_dim_channel') }} as ch on ch.channel_key = o.channel_key
asof left join {{ ref('nf_dim_store') }} as s
    on s.store_id = st.store_id and o.ordered_at >= s.valid_from
asof left join {{ ref('nf_dim_product') }} as p
    on p.product_id = pr.product_id and o.ordered_at >= p.valid_from
where o.is_current and o.order_key in (select order_key from changed)
