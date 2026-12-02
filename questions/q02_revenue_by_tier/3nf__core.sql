-- Q02 on the 3NF core. As-was: the tier record in effect at the order time, from
-- customer_tier_history. As-is: the current tier record. Guests have no customer_key.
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

tagged as (
    select
        n.net,
        coalesce(t_then.tier_code, 'GUEST') as tier_at_order,
        coalesce(t_now.tier_code, 'GUEST') as tier_current
    from order_net as n
    left join customer_tier_history as h_then
        on h_then.customer_key = n.customer_key
        and n.ordered_at >= h_then.eff_from and n.ordered_at < h_then.eff_to
    left join membership_tier as t_then on t_then.tier_key = h_then.tier_key
    left join customer_tier_history as h_now
        on h_now.customer_key = n.customer_key and h_now.is_current
    left join membership_tier as t_now on t_now.tier_key = h_now.tier_key
)

select 'at_order' as perspective, tier_at_order as tier_code, sum(net) as net_revenue
from tagged
group by tier_at_order

union all

select 'current' as perspective, tier_current as tier_code, sum(net) as net_revenue
from tagged
group by tier_current
