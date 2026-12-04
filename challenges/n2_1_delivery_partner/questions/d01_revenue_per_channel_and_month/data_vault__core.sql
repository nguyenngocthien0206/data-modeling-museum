-- d01 on the Data Vault core: POS orders from their satellites and the bridge, partner orders
-- from the new satellites; the channel is POS context, or delivery for the partner.
with pos_orders as (
    select order_hk, ordered_at, status, channel_code
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

pos_lines as (
    select order_line_hk, line_amount
    from sat_order_line
    qualify row_number() over (partition by order_line_hk order by load_date desc) = 1
),

pos_discounts as (
    select l.order_hk, s.discount_amount
    from link_order_promotion as l
    inner join sat_order_promotion as s on s.order_promotion_hk = l.order_promotion_hk
    qualify row_number() over (partition by s.order_promotion_hk order by s.load_date desc) = 1
),

pos_net as (
    select
        g.order_hk,
        g.customer_hk,
        o.ordered_at,
        o.channel_code,
        g.gross - coalesce(d.discount, 0) as net
    from pos_orders as o
    inner join (
        select b.order_hk, b.customer_hk, sum(li.line_amount) as gross
        from bridge_order_line as b
        inner join pos_lines as li on li.order_line_hk = b.order_line_hk
        group by b.order_hk, b.customer_hk
    ) as g on g.order_hk = o.order_hk
    left join (
        select order_hk, sum(discount_amount) as discount from pos_discounts group by order_hk
    ) as d on d.order_hk = o.order_hk
    where o.status = 'completed'
),

partner_orders as (
    select partner_order_hk, ordered_at, status
    from sat_partner_order
    qualify row_number() over (partition by partner_order_hk order by load_date desc) = 1
),

partner_lines as (
    select l.partner_order_hk, s.line_amount
    from link_partner_order_line as l
    inner join sat_partner_order_line as s on s.partner_order_line_hk = l.partner_order_line_hk
    qualify row_number() over (partition by s.partner_order_line_hk order by s.load_date desc) = 1
),

partner_net as (
    select o.partner_order_hk, lp.partner_customer_hk, o.ordered_at, sum(li.line_amount) as net
    from partner_orders as o
    inner join partner_lines as li on li.partner_order_hk = o.partner_order_hk
    inner join link_partner_order as lp on lp.partner_order_hk = o.partner_order_hk
    where o.status = 'completed'
    group by o.partner_order_hk, lp.partner_customer_hk, o.ordered_at
)

select
    cast(date_trunc('month', ordered_at) as date) as month_start,
    channel_code,
    sum(net) as net_revenue
from (
    select ordered_at, channel_code, net from pos_net
    union all
    select ordered_at, 'delivery' as channel_code, net from partner_net
)
group by month_start, channel_code
