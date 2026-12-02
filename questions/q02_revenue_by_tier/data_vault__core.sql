-- Q02 on the Data Vault core. Satellites carry no end dates: the interval of each
-- membership row is derived from the business time of the next one. As-was takes the row
-- in effect at the order time, as-is the newest row. Guests have the zero key.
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
    select b.order_hk, b.customer_hk, sum(li.line_amount) as gross
    from bridge_order_line as b
    inner join lines as li on li.order_line_hk = b.order_line_hk
    group by b.order_hk, b.customer_hk
),

order_discount as (
    select order_hk, sum(discount_amount) as discount
    from discounts
    group by order_hk
),

order_net as (
    select g.customer_hk, o.ordered_at, g.gross - coalesce(d.discount, 0) as net
    from orders as o
    inner join order_gross as g on g.order_hk = o.order_hk
    left join order_discount as d on d.order_hk = o.order_hk
    where o.status = 'completed'
),

membership as (
    select
        customer_hk,
        tier_code,
        updated_at as valid_from,
        lead(updated_at) over (partition by customer_hk order by load_date) as valid_to,
        row_number() over (partition by customer_hk order by load_date desc) = 1 as is_newest
    from sat_customer_membership
),

tagged as (
    select
        n.net,
        coalesce(m_then.tier_code, 'GUEST') as tier_at_order,
        coalesce(m_now.tier_code, 'GUEST') as tier_current
    from order_net as n
    left join membership as m_then
        on m_then.customer_hk = n.customer_hk
        and n.ordered_at >= m_then.valid_from
        and (m_then.valid_to is null or n.ordered_at < m_then.valid_to)
    left join membership as m_now
        on m_now.customer_hk = n.customer_hk and m_now.is_newest
)

select 'at_order' as perspective, tier_at_order as tier_code, sum(net) as net_revenue
from tagged
group by tier_at_order

union all

select 'current' as perspective, tier_current as tier_code, sum(net) as net_revenue
from tagged
group by tier_current
