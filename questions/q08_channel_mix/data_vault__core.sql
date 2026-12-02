-- Q08 on the Data Vault core: the channel code is context on the order satellite; the
-- store comes from the bridge.
with orders as (
    select order_hk, ordered_at, status, channel_code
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

monthly as (
    select
        hs.store_id,
        cast(date_trunc('month', o.ordered_at) as date) as month_start,
        o.channel_code,
        sum(g.gross - coalesce(d.discount, 0)) as net_revenue
    from orders as o
    inner join order_gross as g on g.order_hk = o.order_hk
    inner join hub_store as hs on hs.store_hk = g.store_hk
    left join order_discount as d on d.order_hk = o.order_hk
    where o.status = 'completed'
    group by hs.store_id, month_start, o.channel_code
)

select
    store_id,
    month_start,
    channel_code,
    net_revenue,
    net_revenue / sum(net_revenue) over (partition by store_id, month_start) as revenue_share
from monthly
