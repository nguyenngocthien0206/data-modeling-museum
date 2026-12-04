-- d02 on the OBT intermediate layer: partner customers are resolved in their building block.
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
),

spend as (
    select 'member-' || customer_id as customer_ref, net as pos_net, 0 as delivery_net
    from pos_net
    where customer_id is not null
    union all
    select
        coalesce('member-' || customer_id, 'partner-' || partner_customer_id) as customer_ref,
        0 as pos_net,
        net as delivery_net
    from partner_net
),

names as (
    select 'member-' || customer_id as customer_ref, full_name
    from int_customer_versions
    where is_current
    union all
    select 'partner-' || partner_customer_id, full_name
    from int_partner_customers
    where not is_member
)

select
    s.customer_ref,
    n.full_name,
    sum(s.pos_net) as pos_net,
    sum(s.delivery_net) as delivery_net,
    sum(s.pos_net + s.delivery_net) as total_net
from spend as s
inner join names as n on n.customer_ref = s.customer_ref
group by s.customer_ref, n.full_name
