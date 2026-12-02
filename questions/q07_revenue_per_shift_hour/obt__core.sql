-- Q07 on the OBT intermediate layer: revenue per cashier and month, hours per employee and
-- month from the corrected shifts.
with order_net as (
    select
        l.order_id,
        any_value(l.store_id) as store_id,
        any_value(l.customer_id) as customer_id,
        any_value(l.cashier_employee_id) as cashier_employee_id,
        any_value(l.channel_code) as channel_code,
        any_value(l.ordered_at) as ordered_at,
        sum(l.line_amount) - coalesce(any_value(p.order_discount), 0) as net
    from int_order_lines as l
    left join int_order_promotions as p on p.order_id = l.order_id
    where l.status = 'completed'
    group by l.order_id
),

revenue as (
    select
        cashier_employee_id as employee_id,
        cast(date_trunc('month', ordered_at) as date) as month_start,
        sum(net) as net_revenue
    from order_net
    group by employee_id, month_start
),

hours as (
    select
        employee_id,
        cast(date_trunc('month', shift_start) as date) as month_start,
        sum(epoch(shift_end - shift_start) / 3600.0) as worked_hours
    from int_shifts
    group by employee_id, month_start
)

select
    h.employee_id,
    h.month_start,
    coalesce(r.net_revenue, 0) as net_revenue,
    h.worked_hours,
    coalesce(r.net_revenue, 0) / h.worked_hours as revenue_per_hour
from hours as h
left join revenue as r on r.employee_id = h.employee_id and r.month_start = h.month_start
