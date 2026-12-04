-- Delivery partner order lines with their order header, newest version of both, the
-- resolved customer and the product the partner's SKU names.
{{ config(materialized='incremental', unique_key='partner_order_id', incremental_strategy='delete+insert') }}

with changed as (
    select partner_order_id from {{ ref('stg_partner_order__versions') }}
    {%- if is_incremental() %}
    where _load_date > (select max(load_date) from {{ this }})
    {%- endif %}
    union
    select partner_order_id from {{ ref('stg_partner_order_line__versions') }}
    {%- if is_incremental() %}
    where _load_date > (select max(load_date) from {{ this }})
    {%- endif %}
)

select
    l.partner_order_id,
    l.line_no,
    p.product_id,
    l.quantity,
    l.unit_price,
    l.line_amount,
    o.store_id,
    o.partner_customer_id,
    c.customer_id,
    c.full_name as customer_name,
    o.ordered_at,
    o.status,
    greatest(o._load_date, max(l._load_date) over (partition by l.partner_order_id)) as load_date
from {{ ref('stg_partner_order_line') }} as l
inner join {{ ref('stg_partner_order') }} as o on o.partner_order_id = l.partner_order_id
inner join {{ ref('int_partner_customers') }} as c on c.partner_customer_id = o.partner_customer_id
inner join {{ ref('stg_product') }} as p on p.sku = l.sku
where l.partner_order_id in (select partner_order_id from changed)
