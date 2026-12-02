-- Q09 on the Data Vault core: opening and closing dates from the newest store satellite
-- row; revenue per store and month through the bridge.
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
    select b.order_hk, b.store_hk, sum(li.line_amount) as gross
    from bridge_order_line as b
    inner join lines as li on li.order_line_hk = b.order_line_hk
    group by b.order_hk, b.store_hk
),

order_discount as (
    select order_hk, sum(discount_amount) as discount
    from discounts
    group by order_hk
),

store_month as (
    select
        g.store_hk,
        cast(date_trunc('month', o.ordered_at) as date) as month_start,
        sum(g.gross - coalesce(d.discount, 0)) as net_revenue
    from orders as o
    inner join order_gross as g on g.order_hk = o.order_hk
    left join order_discount as d on d.order_hk = o.order_hk
    where o.status = 'completed'
    group by g.store_hk, month_start
),

stores as (
    select store_hk, opened_on, closed_on
    from sat_store
    where store_hk <> '00000000000000000000000000000000'
    qualify row_number() over (partition by store_hk order by load_date desc) = 1
),

months as (
    select distinct month_start
    from store_month
    where month_start - to_months(12) >= (select min(month_start) from store_month)
),

comparable as (
    select m.month_start, s.store_hk
    from months as m
    cross join stores as s
    where s.opened_on <= m.month_start - to_months(12)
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
    on this_year.store_hk = c.store_hk and this_year.month_start = c.month_start
left join store_month as last_year
    on last_year.store_hk = c.store_hk and last_year.month_start = c.month_start - to_months(12)
group by c.month_start
