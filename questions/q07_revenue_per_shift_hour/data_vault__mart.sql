-- Q07 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- Q07 on the Kimball star: drill across the sales and shift facts. Each fact is summed to
-- the same grain (employee, month) through the conformed date and employee dimensions,
-- then the two results are joined.
with revenue as (
    select f.employee_id, d.month_start, sum(f.net_amount) as net_revenue
    from fct_sales_line as f
    inner join dim_date as d on d.date_key = f.date_key
    where f.order_status = 'completed'
    group by f.employee_id, d.month_start
),

hours as (
    select s.employee_id, d.month_start, sum(s.shift_hours) as worked_hours
    from fct_shift as s
    inner join dim_date as d on d.date_key = s.date_key
    group by s.employee_id, d.month_start
)

select
    h.employee_id,
    h.month_start,
    coalesce(r.net_revenue, 0) as net_revenue,
    h.worked_hours,
    coalesce(r.net_revenue, 0) / h.worked_hours as revenue_per_hour
from hours as h
left join revenue as r on r.employee_id = h.employee_id and r.month_start = h.month_start
