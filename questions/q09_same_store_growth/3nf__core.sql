-- Q09 on the 3NF core. Opening and closing dates from the current store status records;
-- revenue per store and month from the current orders.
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

store_month as (
    select
        o.store_key,
        cast(date_trunc('month', o.ordered_at) as date) as month_start,
        sum(g.amount - coalesce(d.amount, 0)) as net_revenue
    from sales_order as o
    inner join gross as g on g.order_key = o.order_key
    left join discount as d on d.order_key = o.order_key
    where o.is_current and o.status = 'completed'
    group by o.store_key, month_start
),

months as (
    select distinct month_start
    from store_month
    where month_start - to_months(12) >= (select min(month_start) from store_month)
),

comparable as (
    select m.month_start, h.store_key
    from months as m
    cross join store_status_history as h
    where h.is_current
      and h.opened_on <= m.month_start - to_months(12)
      and (h.closed_on is null or h.closed_on > m.month_start + to_months(1) - to_days(1))
)

select
    c.month_start,
    count(*) as comparable_stores,
    sum(coalesce(this_year.net_revenue, 0)) as revenue_this_year,
    sum(coalesce(last_year.net_revenue, 0)) as revenue_last_year,
    sum(coalesce(this_year.net_revenue, 0)) / sum(coalesce(last_year.net_revenue, 0)) - 1 as growth
from comparable as c
left join store_month as this_year
    on this_year.store_key = c.store_key and this_year.month_start = c.month_start
left join store_month as last_year
    on last_year.store_key = c.store_key and last_year.month_start = c.month_start - to_months(12)
group by c.month_start
