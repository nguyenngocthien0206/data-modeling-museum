-- Q07: the two wide tables, each summed to employee and month, then joined.
with revenue as (
    select cashier_employee_id as employee_id, order_month_start as month_start,
        sum(net_amount) as net_revenue
    from obt_sales
    where order_status = 'completed'
    group by cashier_employee_id, order_month_start
),

hours as (
    select employee_id, shift_month_start as month_start, sum(shift_hours) as worked_hours
    from obt_shifts
    group by employee_id, shift_month_start
)

select
    h.employee_id,
    h.month_start,
    coalesce(r.net_revenue, 0) as net_revenue,
    h.worked_hours,
    coalesce(r.net_revenue, 0) / h.worked_hours as revenue_per_hour
from hours as h
left join revenue as r on r.employee_id = h.employee_id and r.month_start = h.month_start
