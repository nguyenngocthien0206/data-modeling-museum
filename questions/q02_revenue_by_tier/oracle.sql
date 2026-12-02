-- Q02 reference answer, straight from the raw landing (no staging, no model).
-- Point in time: each customer version is valid from its updated_at until the next one's.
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

order_net as (
    select o.order_id, o.customer_id, o.ordered_at, g.amount - coalesce(d.amount, 0) as net
    from orders as o
    inner join gross as g on g.order_id = o.order_id
    left join discount as d on d.order_id = o.order_id
    where o.status = 'completed'
),

customer_versions as (
    select
        customer_id,
        tier_code,
        updated_at as valid_from,
        lead(updated_at) over (partition by customer_id order by updated_at, _load_date) as valid_to,
        row_number() over (
            partition by customer_id order by updated_at desc, _load_date desc
        ) = 1 as is_latest
    from landing_customer
),

tagged as (
    select
        n.net,
        coalesce(at_order.tier_code, 'GUEST') as tier_at_order,
        coalesce(latest.tier_code, 'GUEST') as tier_current
    from order_net as n
    left join customer_versions as at_order
        on at_order.customer_id = n.customer_id
        and n.ordered_at >= at_order.valid_from
        and (at_order.valid_to is null or n.ordered_at < at_order.valid_to)
    left join customer_versions as latest
        on latest.customer_id = n.customer_id and latest.is_latest
)

select 'at_order' as perspective, tier_at_order as tier_code, cast(sum(net) as bigint) as net_revenue
from tagged
group by tier_at_order

union all

select 'current' as perspective, tier_current as tier_code, cast(sum(net) as bigint) as net_revenue
from tagged
group by tier_current

order by perspective, tier_code
