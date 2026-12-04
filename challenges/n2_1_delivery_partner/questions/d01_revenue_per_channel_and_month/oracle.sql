-- d01 reference answer, straight from the raw landing.
with pos_orders as (
    select *
    from landing_sales_order
    qualify row_number() over (
        partition by order_id order by _load_date desc, updated_at desc
    ) = 1
),

pos_lines as (
    select *
    from landing_order_line
    qualify row_number() over (
        partition by order_id, line_no order by _load_date desc, updated_at desc
    ) = 1
),

pos_promotions as (
    select *
    from landing_order_promotion
    qualify row_number() over (
        partition by order_id, promotion_id order by _load_date desc, updated_at desc
    ) = 1
),

pos_net as (
    select
        o.order_id,
        o.customer_id,
        o.channel_code,
        o.ordered_at,
        g.amount - coalesce(d.amount, 0) as net
    from pos_orders as o
    inner join (
        select order_id, sum(line_amount) as amount from pos_lines group by order_id
    ) as g on g.order_id = o.order_id
    left join (
        select order_id, sum(discount_amount) as amount from pos_promotions group by order_id
    ) as d on d.order_id = o.order_id
    where o.status = 'completed'
),

partner_orders as (
    select *
    from landing_partner_order
    qualify row_number() over (
        partition by partner_order_id order by _load_date desc, updated_at desc
    ) = 1
),

partner_lines as (
    select *
    from landing_partner_order_line
    qualify row_number() over (
        partition by partner_order_id, line_no order by _load_date desc, updated_at desc
    ) = 1
),

partner_net as (
    select o.partner_order_id, o.partner_customer_id, o.ordered_at, sum(l.line_amount) as net
    from partner_orders as o
    inner join partner_lines as l on l.partner_order_id = o.partner_order_id
    where o.status = 'completed'
    group by o.partner_order_id, o.partner_customer_id, o.ordered_at
)

select
    cast(date_trunc('month', ordered_at) as date) as month_start,
    channel_code,
    cast(sum(net) as bigint) as net_revenue
from (
    select ordered_at, channel_code, net from pos_net
    union all
    select ordered_at, 'delivery' as channel_code, net from partner_net
)
group by month_start, channel_code
order by month_start, channel_code
