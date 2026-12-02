-- Q09 on the OBT intermediate layer: opening and closing dates from the current store
-- versions, revenue per store and month from the corrected orders.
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

store_month as (
    select store_id, cast(date_trunc('month', ordered_at) as date) as month_start,
        sum(net) as net_revenue
    from order_net
    group by store_id, month_start
),

months as (
    select distinct month_start
    from store_month
    where month_start - to_months(12) >= (select min(month_start) from store_month)
),

comparable as (
    select m.month_start, s.store_id
    from months as m
    cross join int_store_versions as s
    where s.is_current
      and s.opened_on <= m.month_start - to_months(12)
      and (s.closed_on is null or s.closed_on > m.month_start + to_months(1) - to_days(1))
)

select
    c.month_start,
    count(*) as comparable_stores,
    sum(coalesce(this_year.net_revenue, 0)) as revenue_this_year,
    sum(coalesce(last_year.net_revenue, 0)) as revenue_last_year,
    sum(coalesce(this_year.net_revenue, 0)) / sum(coalesce(last_year.net_revenue, 0)) - 1 as growth
from comparable as c
left join store_month as this_year
    on this_year.store_id = c.store_id and this_year.month_start = c.month_start
left join store_month as last_year
    on last_year.store_id = c.store_id and last_year.month_start = c.month_start - to_months(12)
group by c.month_start
