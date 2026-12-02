-- Q09 reference answer, straight from the raw landing (no staging, no model).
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

stores as (
    select *
    from landing_store
    qualify row_number() over (
        partition by store_id order by _load_date desc, updated_at desc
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

store_month as (
    select
        o.store_id,
        cast(date_trunc('month', o.ordered_at) as date) as month_start,
        sum(g.amount - coalesce(d.amount, 0)) as net_revenue
    from orders as o
    inner join gross as g on g.order_id = o.order_id
    left join discount as d on d.order_id = o.order_id
    where o.status = 'completed'
    group by o.store_id, month_start
),

data_months as (
    select min(month_start) as first_month, max(month_start) as last_month from store_month
),

months as (
    select distinct month_start
    from store_month
    where month_start - to_months(12) >= (select first_month from data_months)
),

comparable as (
    select m.month_start, s.store_id
    from months as m
    cross join stores as s
    where s.opened_on <= m.month_start - to_months(12)
      and (s.closed_on is null or s.closed_on > m.month_start + to_months(1) - to_days(1))
)

select
    c.month_start,
    count(*) as comparable_stores,
    cast(sum(coalesce(this_year.net_revenue, 0)) as bigint) as revenue_this_year,
    cast(sum(coalesce(last_year.net_revenue, 0)) as bigint) as revenue_last_year,
    sum(coalesce(this_year.net_revenue, 0)) / sum(coalesce(last_year.net_revenue, 0)) - 1 as growth
from comparable as c
left join store_month as this_year
    on this_year.store_id = c.store_id and this_year.month_start = c.month_start
left join store_month as last_year
    on last_year.store_id = c.store_id and last_year.month_start = c.month_start - to_months(12)
group by c.month_start
order by c.month_start
