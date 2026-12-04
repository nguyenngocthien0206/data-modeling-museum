-- d02 on the Data Vault core: POS spend by member hub key, partner spend through the same-as
-- link to the member when there is one; names from the newest personal data satellites.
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
),

member_names as (
    select h.customer_hk, 'member-' || h.customer_id as customer_ref, s.full_name
    from hub_customer as h
    inner join sat_customer_pii as s on s.customer_hk = h.customer_hk
    qualify row_number() over (partition by h.customer_hk order by s.load_date desc) = 1
),

partner_refs as (
    select
        h.partner_customer_hk,
        coalesce(m.customer_ref, 'partner-' || h.partner_customer_id) as customer_ref,
        coalesce(m.full_name, s.full_name) as full_name
    from hub_partner_customer as h
    inner join sat_partner_customer_pii as s on s.partner_customer_hk = h.partner_customer_hk
    left join sal_customer as sa on sa.partner_customer_hk = h.partner_customer_hk
    left join member_names as m on m.customer_hk = sa.customer_hk
    qualify row_number() over (partition by h.partner_customer_hk order by s.load_date desc) = 1
),

spend as (
    select m.customer_ref, m.full_name, p.net as pos_net, 0 as delivery_net
    from pos_net as p
    inner join member_names as m on m.customer_hk = p.customer_hk
    union all
    select r.customer_ref, r.full_name, 0 as pos_net, p.net as delivery_net
    from partner_net as p
    inner join partner_refs as r on r.partner_customer_hk = p.partner_customer_hk
)

select
    customer_ref,
    full_name,
    sum(pos_net) as pos_net,
    sum(delivery_net) as delivery_net,
    sum(pos_net + delivery_net) as total_net
from spend
group by customer_ref, full_name
