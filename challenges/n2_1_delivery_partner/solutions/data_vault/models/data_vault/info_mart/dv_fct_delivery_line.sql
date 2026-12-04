-- Delivery sales at order line grain, from the partner order links and the newest rows of
-- their satellites, with the mart's conformed date, store, product and channel dimensions.
{{ config(
    alias='fct_delivery_line',
    materialized='incremental',
    unique_key='partner_order_id',
    incremental_strategy='delete+insert'
) }}
-- depends_on: {{ ref('sat_partner_order_line') }}

with changed as (
    select partner_order_hk from {{ ref('sat_partner_order') }}
    {%- if is_incremental() %}
    where load_date > (select coalesce(max(_load_date), date '1900-01-01') from {{ this }})
    {%- endif %}
    union
    select l.partner_order_hk
    from {{ ref('sat_partner_order_line') }} as s
    inner join {{ ref('link_partner_order_line') }} as l on l.partner_order_line_hk = s.partner_order_line_hk
    {%- if is_incremental() %}
    where s.load_date > (select coalesce(max(_load_date), date '1900-01-01') from {{ this }})
    {%- endif %}
),

orders as (
    select partner_order_hk, ordered_at, status, load_date
    from {{ ref('sat_partner_order') }}
    where partner_order_hk in (select partner_order_hk from changed)
    qualify row_number() over (partition by partner_order_hk order by load_date desc) = 1
),

lines as (
    select l.partner_order_hk, l.line_no, s.sku, s.quantity, s.unit_price, s.line_amount, s.load_date
    from {{ ref('link_partner_order_line') }} as l
    inner join {{ ref('sat_partner_order_line') }} as s on s.partner_order_line_hk = l.partner_order_line_hk
    where l.partner_order_hk in (select partner_order_hk from changed)
    qualify row_number() over (partition by s.partner_order_line_hk order by s.load_date desc) = 1
),

placed as (
    select lp.partner_order_hk, ho.partner_order_id, hpc.partner_customer_id, hs.store_id
    from {{ ref('link_partner_order') }} as lp
    inner join {{ ref('hub_partner_order') }} as ho on ho.partner_order_hk = lp.partner_order_hk
    inner join {{ ref('hub_partner_customer') }} as hpc on hpc.partner_customer_hk = lp.partner_customer_hk
    inner join {{ ref('hub_store') }} as hs on hs.store_hk = lp.store_hk
),

products as (
    select hp.product_id, s.sku
    from {{ ref('hub_product') }} as hp
    inner join {{ ref('sat_product') }} as s on s.product_hk = hp.product_hk
    qualify row_number() over (partition by hp.product_hk order by s.load_date desc) = 1
)

select
    pl.partner_order_id,
    li.line_no,
    cast(strftime(o.ordered_at, '%Y%m%d') as integer) as date_key,
    o.ordered_at,
    s.store_key,
    c.delivery_customer_key,
    p.product_key,
    ch.channel_key,
    pl.store_id,
    c.customer_id,
    pl.partner_customer_id,
    pr.product_id,
    o.status as order_status,
    li.quantity,
    li.unit_price,
    li.line_amount as gross_amount,
    li.line_amount as net_amount,
    greatest(o.load_date, li.load_date) as _load_date
from orders as o
inner join lines as li on li.partner_order_hk = o.partner_order_hk
inner join placed as pl on pl.partner_order_hk = o.partner_order_hk
inner join products as pr on pr.sku = li.sku
inner join {{ ref('dv_dim_delivery_customer') }} as c on c.partner_customer_id = pl.partner_customer_id
inner join {{ ref('dv_dim_channel') }} as ch on ch.channel_code = 'delivery'
asof left join {{ ref('dv_dim_store') }} as s
    on s.store_id = pl.store_id and o.ordered_at >= s.valid_from
asof left join {{ ref('dv_dim_product') }} as p
    on p.product_id = pr.product_id and o.ordered_at >= p.valid_from
