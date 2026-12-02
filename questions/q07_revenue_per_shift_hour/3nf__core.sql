-- Q07 on the 3NF core: revenue per cashier and month from the current orders, hours per
-- employee and month from the current shifts, joined on the employee warehouse key.
with gross as (
    select order_key, sum(line_amount) as amount
    from order_line
    where is_current
    group by order_key
),

discount as (
    select order_key, sum(discount_amount) as amount
    from order_promotion
    where is_current
    group by order_key
),

revenue as (
    select
        o.cashier_employee_key as employee_key,
        cast(date_trunc('month', o.ordered_at) as date) as month_start,
        sum(g.amount - coalesce(d.amount, 0)) as net_revenue
    from sales_order as o
    inner join gross as g on g.order_key = o.order_key
    left join discount as d on d.order_key = o.order_key
    where o.is_current and o.status = 'completed'
    group by employee_key, month_start
),

hours as (
    select
        employee_key,
        cast(date_trunc('month', shift_start) as date) as month_start,
        sum(epoch(shift_end - shift_start) / 3600.0) as worked_hours
    from shift
    where is_current
    group by employee_key, month_start
)

select
    e.employee_id,
    h.month_start,
    coalesce(r.net_revenue, 0) as net_revenue,
    h.worked_hours,
    coalesce(r.net_revenue, 0) / h.worked_hours as revenue_per_hour
from hours as h
inner join employee as e on e.employee_key = h.employee_key
left join revenue as r on r.employee_key = h.employee_key and r.month_start = h.month_start
