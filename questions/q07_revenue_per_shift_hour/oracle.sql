-- Q07 reference answer, straight from the raw landing (no staging, no model).
with orders as (
    select *
    from landing_sales_order
    qualify row_number() over (
        partition by order_id order by _load_date desc, updated_at desc
    ) = 1
),

lines as (
    select *
    from landing_order_line
    qualify row_number() over (
        partition by order_id, line_no order by _load_date desc, updated_at desc
    ) = 1
),

promotions as (
    select *
    from landing_order_promotion
    qualify row_number() over (
        partition by order_id, promotion_id order by _load_date desc, updated_at desc
    ) = 1
),

shifts as (
    select *
    from landing_shift
    qualify row_number() over (
        partition by shift_id order by _load_date desc, updated_at desc
    ) = 1
),

gross as (
    select order_id, sum(line_amount) as amount
    from lines
    group by order_id
),

discount as (
    select order_id, sum(discount_amount) as amount
    from promotions
    group by order_id
),

revenue as (
    select
        o.cashier_employee_id as employee_id,
        cast(date_trunc('month', o.ordered_at) as date) as month_start,
        sum(g.amount - coalesce(d.amount, 0)) as net_revenue
    from orders as o
    inner join gross as g on g.order_id = o.order_id
    left join discount as d on d.order_id = o.order_id
    where o.status = 'completed'
    group by employee_id, month_start
),

hours as (
    select
        employee_id,
        cast(date_trunc('month', shift_start) as date) as month_start,
        sum(epoch(shift_end - shift_start)) / 3600.0 as worked_hours
    from shifts
    group by employee_id, month_start
)

select
    h.employee_id,
    h.month_start,
    cast(coalesce(r.net_revenue, 0) as bigint) as net_revenue,
    h.worked_hours,
    coalesce(r.net_revenue, 0) / h.worked_hours as revenue_per_hour
from hours as h
left join revenue as r on r.employee_id = h.employee_id and r.month_start = h.month_start
order by h.employee_id, h.month_start
