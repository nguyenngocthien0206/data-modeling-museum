-- Q09 on obt_sales: revenue per store and month, and the stores' opening and current
-- closing dates, all from the same rows.
with store_month as (
    select store_id, order_month_start as month_start, sum(net_amount) as net_revenue
    from obt_sales
    where order_status = 'completed' and sales_source = 'pos'
    group by store_id, order_month_start
),

stores as (
    select distinct store_id, store_opened_on, store_closed_on_current
    from obt_sales
),

months as (
    select distinct month_start
    from store_month
    where month_start - to_months(12) >= (select min(month_start) from store_month)
),

comparable as (
    select m.month_start, s.store_id
    from months as m
    cross join stores as s
    where s.store_opened_on <= m.month_start - to_months(12)
      and (
          s.store_closed_on_current is null
          or s.store_closed_on_current > m.month_start + to_months(1) - to_days(1)
      )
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
