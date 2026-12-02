-- Q07 on the Data Vault core: revenue per cashier and month through the bridge, hours
-- from the shift link and the newest row of its satellite, joined on the employee hub key.
with orders as (
    select order_hk, ordered_at, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

lines as (
    select order_line_hk, line_amount
    from sat_order_line
    qualify row_number() over (partition by order_line_hk order by load_date desc) = 1
),

discounts as (
    select l.order_hk, s.discount_amount
    from link_order_promotion as l
    inner join sat_order_promotion as s on s.order_promotion_hk = l.order_promotion_hk
    qualify row_number() over (partition by s.order_promotion_hk order by s.load_date desc) = 1
),

order_gross as (
    select b.order_hk, b.employee_hk, sum(li.line_amount) as gross
    from bridge_order_line as b
    inner join lines as li on li.order_line_hk = b.order_line_hk
    group by b.order_hk, b.employee_hk
),

order_discount as (
    select order_hk, sum(discount_amount) as discount
    from discounts
    group by order_hk
),

revenue as (
    select
        g.employee_hk,
        cast(date_trunc('month', o.ordered_at) as date) as month_start,
        sum(g.gross - coalesce(d.discount, 0)) as net_revenue
    from orders as o
    inner join order_gross as g on g.order_hk = o.order_hk
    left join order_discount as d on d.order_hk = o.order_hk
    where o.status = 'completed'
    group by g.employee_hk, month_start
),

shifts as (
    select l.employee_hk, s.shift_start, s.shift_end
    from link_shift as l
    inner join sat_shift as s on s.shift_hk = l.shift_hk
    qualify row_number() over (partition by s.shift_hk order by s.load_date desc) = 1
),

hours as (
    select
        employee_hk,
        cast(date_trunc('month', shift_start) as date) as month_start,
        sum(epoch(shift_end - shift_start) / 3600.0) as worked_hours
    from shifts
    group by employee_hk, month_start
)

select
    he.employee_id,
    h.month_start,
    coalesce(r.net_revenue, 0) as net_revenue,
    h.worked_hours,
    coalesce(r.net_revenue, 0) / h.worked_hours as revenue_per_hour
from hours as h
inner join hub_employee as he on he.employee_hk = h.employee_hk
left join revenue as r on r.employee_hk = h.employee_hk and r.month_start = h.month_start
