-- Sales at order line grain: one row per order line, final version of every source row.
-- The order-level discount is allocated to lines in proportion to their gross amount, with
-- largest-remainder rounding so the lines of an order add up to its discount exactly.
-- Each row points to the dimension versions in effect at the order time (as-was), and also
-- carries the durable natural keys so any report can join to the current rows (as-is).
{{ config(materialized='incremental', unique_key='order_id', incremental_strategy='delete+insert') }}

with changed as (
    {{ kimball_changed_keys([
        'stg_sales_order__versions', 'stg_order_line__versions', 'stg_order_promotion__versions'
    ], 'order_id') }}
),

orders as (
    select * from {{ ref('stg_sales_order') }}
    where order_id in (select order_id from changed)
),

lines as (
    select * from {{ ref('stg_order_line') }}
    where order_id in (select order_id from changed)
),

order_promotions as (
    select * from {{ ref('stg_order_promotion') }}
    where order_id in (select order_id from changed)
),

order_discount as (
    select order_id, sum(discount_amount) as discount, max(_load_date) as _load_date
    from order_promotions
    group by order_id
),

with_order as (
    select
        l.order_id,
        l.line_no,
        l.product_id,
        l.quantity,
        l.unit_price,
        l.line_amount as gross_amount,
        o.store_id,
        o.customer_id,
        o.cashier_employee_id,
        o.channel_code,
        o.ordered_at,
        o.status,
        coalesce(d.discount, 0) as order_discount,
        sum(l.line_amount) over (partition by l.order_id) as order_gross,
        d.order_id is not null as has_promotion,
        greatest(
            o._load_date,
            max(l._load_date) over (partition by l.order_id),
            coalesce(d._load_date, o._load_date)
        ) as _load_date
    from lines as l
    inner join orders as o on o.order_id = l.order_id
    left join order_discount as d on d.order_id = l.order_id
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
    coalesce(e.employee_key, e_first.employee_key) as employee_key,
    ch.channel_key,
    case when a.has_promotion then a.order_id else -1 end as promotion_group_key,
    a.store_id,
    coalesce(a.customer_id, -1) as customer_id,
    a.product_id,
    a.cashier_employee_id as employee_id,
    a.status as order_status,
    a.quantity,
    a.unit_price,
    a.gross_amount,
    a.discount_amount,
    a.gross_amount - a.discount_amount as net_amount,
    a._load_date
from allocated as a
asof left join {{ ref('dim_store') }} as s
    on s.store_id = a.store_id and a.ordered_at >= s.valid_from
asof left join {{ ref('dim_customer') }} as c
    on c.customer_id = a.customer_id and a.ordered_at >= c.valid_from
asof left join {{ ref('dim_product') }} as p
    on p.product_id = a.product_id and a.ordered_at >= p.valid_from
asof left join {{ ref('dim_employee') }} as e
    on e.employee_id = a.cashier_employee_id and a.ordered_at >= e.valid_from
-- A new hire can ring up sales from 06:00 on the hiring day, before the HR row is written
-- later that day: such early facts take the employee's first version.
left join {{ ref('dim_employee') }} as e_first
    on e_first.employee_id = a.cashier_employee_id and e_first.version_number = 1
inner join {{ ref('dim_channel') }} as ch on ch.channel_code = a.channel_code
