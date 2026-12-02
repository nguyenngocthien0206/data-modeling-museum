-- Q08 on the 3NF core: channel share of net revenue per store and month.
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

monthly as (
    select
        s.store_id,
        cast(date_trunc('month', o.ordered_at) as date) as month_start,
        ch.channel_code,
        sum(g.amount - coalesce(d.amount, 0)) as net_revenue
    from sales_order as o
    inner join store as s on s.store_key = o.store_key
    inner join channel as ch on ch.channel_key = o.channel_key
    inner join gross as g on g.order_key = o.order_key
    left join discount as d on d.order_key = o.order_key
    where o.is_current and o.status = 'completed'
    group by s.store_id, month_start, ch.channel_code
)

select
    store_id,
    month_start,
    channel_code,
    net_revenue,
    net_revenue / sum(net_revenue) over (partition by store_id, month_start) as revenue_share
from monthly
