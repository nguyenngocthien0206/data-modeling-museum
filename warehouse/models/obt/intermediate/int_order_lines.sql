-- Order lines with their order header, newest version of both (corrections and voids
-- applied). load_date is the newest extract that touched the order or the line.
{{ config(materialized='incremental', unique_key='order_id', incremental_strategy='delete+insert') }}

with changed as (
    select order_id from {{ ref('stg_sales_order__versions') }}
    {%- if is_incremental() %}
    where _load_date > (select max(load_date) from {{ this }})
    {%- endif %}
    union
    select order_id from {{ ref('stg_order_line__versions') }}
    {%- if is_incremental() %}
    where _load_date > (select max(load_date) from {{ this }})
    {%- endif %}
)

select
    l.order_id,
    l.line_no,
    l.product_id,
    l.quantity,
    l.unit_price,
    l.line_amount,
    o.store_id,
    o.customer_id,
    o.cashier_employee_id,
    o.channel_code,
    o.ordered_at,
    o.status,
    greatest(o._load_date, max(l._load_date) over (partition by l.order_id)) as load_date
from {{ ref('stg_order_line') }} as l
inner join {{ ref('stg_sales_order') }} as o on o.order_id = l.order_id
where l.order_id in (select order_id from changed)
