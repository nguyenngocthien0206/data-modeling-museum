-- d01 on the OBT intermediate layer: POS order lines and partner order lines.
with pos_net as (
    select
        l.order_id,
        any_value(l.customer_id) as customer_id,
        any_value(l.channel_code) as channel_code,
        any_value(l.ordered_at) as ordered_at,
        sum(l.line_amount) - coalesce(any_value(p.order_discount), 0) as net
    from int_order_lines as l
    left join int_order_promotions as p on p.order_id = l.order_id
    where l.status = 'completed'
    group by l.order_id
),

partner_net as (
    select
        partner_order_id,
        any_value(partner_customer_id) as partner_customer_id,
        any_value(customer_id) as customer_id,
        any_value(ordered_at) as ordered_at,
        sum(line_amount) as net
    from int_partner_order_lines
    where status = 'completed'
    group by partner_order_id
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
