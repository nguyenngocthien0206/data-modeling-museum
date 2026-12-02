-- Q05 on the 3NF core. The address record in effect at the order time (as-was) or the
-- current one (as-is), then up the normalized geography: ward, district, province.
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
),

ward_province as (
    select w.ward_key, p.province_code, p.province_name
    from geo_ward as w
    inner join geo_district as d on d.district_key = w.district_key
    inner join geo_province as p on p.province_key = d.province_key
),

tagged as (
    select
        n.net,
        coalesce(then_p.province_code, 'GUEST') as code_at_order,
        coalesce(then_p.province_name, 'Guest') as name_at_order,
        coalesce(now_p.province_code, 'GUEST') as code_current,
        coalesce(now_p.province_name, 'Guest') as name_current
    from order_net as n
    left join customer_address_history as a_then
        on a_then.customer_key = n.customer_key
        and n.ordered_at >= a_then.eff_from and n.ordered_at < a_then.eff_to
    left join ward_province as then_p on then_p.ward_key = a_then.ward_key
    left join customer_address_history as a_now
        on a_now.customer_key = n.customer_key and a_now.is_current
    left join ward_province as now_p on now_p.ward_key = a_now.ward_key
)

select
    'at_order' as perspective,
    code_at_order as province_code,
    name_at_order as province_name,
    sum(net) as net_revenue
from tagged
group by code_at_order, name_at_order

union all

select
    'current' as perspective,
    code_current as province_code,
    name_current as province_name,
    sum(net) as net_revenue
from tagged
group by code_current, name_current
