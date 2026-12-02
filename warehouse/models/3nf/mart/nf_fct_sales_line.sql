-- Sales at order line grain, from the current versions in the EDW. The order discount is
-- allocated to lines in proportion to their gross amount (largest remainder, so the lines
-- add up to the order discount). Each row points to the dimension versions in effect at
-- the order time (as-was) and carries the durable source ids for as-is reporting.
{{ config(
    alias='fct_sales_line',
    materialized='incremental',
    unique_key='order_id',
    incremental_strategy='delete+insert'
) }}

with changed as (
    {%- for model in ['sales_order', 'order_line', 'order_promotion'] %}
    select order_key from {{ ref(model) }}
    {%- if is_incremental() %}
    where load_date > (select coalesce(max(load_date), date '1900-01-01') from {{ this }})
    {%- endif %}
    {%- if not loop.last %} union{% endif %}
    {%- endfor %}
),

orders as (
    select
        o.order_key,
        o.order_id,
        s.store_id,
        c.customer_id,
        e.employee_id,
        ch.channel_code,
        o.ordered_at,
        o.status,
        o.load_date
    from {{ ref('sales_order') }} as o
    inner join {{ ref('store') }} as s on s.store_key = o.store_key
    left join {{ ref('customer') }} as c on c.customer_key = o.customer_key
    inner join {{ ref('employee') }} as e on e.employee_key = o.cashier_employee_key
    inner join {{ ref('channel') }} as ch on ch.channel_key = o.channel_key
    where o.is_current and o.order_key in (select order_key from changed)
),

lines as (
    select
        l.order_key,
        l.line_no,
        p.product_id,
        l.quantity,
        l.unit_price,
        l.line_amount,
        l.load_date
    from {{ ref('order_line') }} as l
    inner join {{ ref('product') }} as p on p.product_key = l.product_key
    where l.is_current and l.order_key in (select order_key from changed)
),

order_discount as (
    select order_key, sum(discount_amount) as discount, max(load_date) as load_date
    from {{ ref('order_promotion') }}
    where is_current and order_key in (select order_key from changed)
    group by order_key
),

with_order as (
    select
        o.order_id,
        l.line_no,
        l.product_id,
        l.quantity,
        l.unit_price,
        l.line_amount as gross_amount,
        o.store_id,
        o.customer_id,
        o.employee_id,
        o.channel_code,
        o.ordered_at,
        o.status,
        coalesce(d.discount, 0) as order_discount,
        sum(l.line_amount) over (partition by l.order_key) as order_gross,
        d.order_key is not null as has_promotion,
        greatest(
            o.load_date,
            max(l.load_date) over (partition by l.order_key),
            coalesce(d.load_date, o.load_date)
        ) as load_date
    from lines as l
    inner join orders as o on o.order_key = l.order_key
    left join order_discount as d on d.order_key = l.order_key
),

allocated as (
    select
        *,
        (order_discount * gross_amount) // order_gross
        + case
            when row_number() over (
                partition by order_id
                order by (order_discount * gross_amount) % order_gross desc, line_no
            ) <= order_discount - sum((order_discount * gross_amount) // order_gross)
                over (partition by order_id)
            then 1 else 0
        end as discount_amount
    from with_order
)

select
    a.order_id,
    a.line_no,
    cast(strftime(a.ordered_at, '%Y%m%d') as integer) as date_key,
    a.ordered_at,
    s.store_key,
    coalesce(c.customer_key, -1) as customer_key,
    p.product_key,
    e.employee_key,
    ch.channel_key,
    case when a.has_promotion then a.order_id else -1 end as promotion_group_key,
    a.store_id,
    coalesce(a.customer_id, -1) as customer_id,
    a.product_id,
    a.employee_id,
    a.status as order_status,
    a.quantity,
    a.unit_price,
    a.gross_amount,
    a.discount_amount,
    a.gross_amount - a.discount_amount as net_amount,
    a.load_date
from allocated as a
asof left join {{ ref('nf_dim_store') }} as s
    on s.store_id = a.store_id and a.ordered_at >= s.valid_from
asof left join {{ ref('nf_dim_customer') }} as c
    on c.customer_id = a.customer_id and a.ordered_at >= c.valid_from
asof left join {{ ref('nf_dim_product') }} as p
    on p.product_id = a.product_id and a.ordered_at >= p.valid_from
asof left join {{ ref('nf_dim_employee') }} as e
    on e.employee_id = a.employee_id and a.ordered_at >= e.valid_from
inner join {{ ref('nf_dim_channel') }} as ch on ch.channel_code = a.channel_code
