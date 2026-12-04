-- d02 on the 3NF core: the integrated customer is already resolved, so both sources group
-- by the same customer key; the source cross-reference names partner-only customers.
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
,

refs as (
    select
        c.customer_key,
        c.full_name,
        coalesce('member-' || c.customer_id, 'partner-' || x.source_customer_id) as customer_ref
    from customer as c
    left join customer_source_xref as x
        on x.customer_key = c.customer_key and x.source_system = 'delivery_partner'
        and c.customer_id is null
)

select
    r.customer_ref,
    r.full_name,
    coalesce(sum(o.net) filter (where o.source = 'pos'), 0) as pos_net,
    coalesce(sum(o.net) filter (where o.source = 'delivery_partner'), 0) as delivery_net,
    sum(o.net) as total_net
from orders as o
inner join refs as r on r.customer_key = o.customer_key
group by r.customer_ref, r.full_name
