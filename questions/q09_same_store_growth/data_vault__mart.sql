-- Q09 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- Q09 on the Kimball star. Opening and closing dates come from the current store rows
-- (type 7 through the durable store id); revenue from the fact by store and month.
with store_month as (
    select f.store_id, d.month_start, sum(f.net_amount) as net_revenue
    from fct_sales_line as f
    inner join dim_date as d on d.date_key = f.date_key
    where f.order_status = 'completed'
    group by f.store_id, d.month_start
),

months as (
    select distinct month_start
    from store_month
    where month_start - to_months(12) >= (select min(month_start) from store_month)
),

comparable as (
    select m.month_start, s.store_id
    from months as m
    cross join dim_store as s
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
