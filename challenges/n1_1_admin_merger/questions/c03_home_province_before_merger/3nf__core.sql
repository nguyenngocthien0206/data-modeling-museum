-- c03 on the 3NF core: Q05's as-was half (address record in effect at the order time, then
-- ward, district, province), restricted to orders before the merger.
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

order_net as (
    select o.customer_key, o.ordered_at, g.amount - coalesce(d.amount, 0) as net
    from sales_order as o
    inner join gross as g on g.order_key = o.order_key
    left join discount as d on d.order_key = o.order_key
    where o.is_current and o.status = 'completed'
      and o.ordered_at < timestamp '2025-07-01 00:00:00'
),

ward_province as (
    select w.ward_key, p.province_code, p.province_name
    from geo_ward as w
    inner join geo_district as d on d.district_key = w.district_key
    inner join geo_province as p on p.province_key = d.province_key
)

select
    coalesce(wp.province_code, 'GUEST') as province_code,
    coalesce(wp.province_name, 'Guest') as province_name,
    sum(n.net) as net_revenue
from order_net as n
left join customer_address_history as a
    on a.customer_key = n.customer_key
    and n.ordered_at >= a.eff_from and n.ordered_at < a.eff_to
left join ward_province as wp on wp.ward_key = a.ward_key
group by 1, 2
