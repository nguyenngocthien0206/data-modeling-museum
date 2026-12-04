-- d01 on the 3NF core: both sources' orders on integrated channel keys.
with pos_gross as (
    select order_key, sum(line_amount) as amount
    from order_line
    where is_current
    group by order_key
),

pos_discount as (
    select order_key, sum(discount_amount) as amount
    from order_promotion
    where is_current
    group by order_key
),

orders as (
    -- Completed orders of both sources, with their integrated customer and channel.
    select o.customer_key, o.channel_key, o.ordered_at, g.amount - coalesce(d.amount, 0) as net, 'pos' as source
    from sales_order as o
    inner join pos_gross as g on g.order_key = o.order_key
    left join pos_discount as d on d.order_key = o.order_key
    where o.is_current and o.status = 'completed'
    union all
    select o.customer_key, o.channel_key, o.ordered_at, sum(l.line_amount) as net, 'delivery_partner' as source
    from partner_order as o
    inner join partner_order_line as l on l.order_key = o.order_key and l.is_current
    where o.is_current and o.status = 'completed'
    group by o.customer_key, o.channel_key, o.ordered_at, o.order_key
)

select
    cast(date_trunc('month', o.ordered_at) as date) as month_start,
    ch.channel_code,
    sum(o.net) as net_revenue
from orders as o
inner join channel as ch on ch.channel_key = o.channel_key
group by month_start, ch.channel_code
