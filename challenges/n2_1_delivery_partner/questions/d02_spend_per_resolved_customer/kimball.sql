-- d02 on the Kimball star: POS spend by the member's durable id, delivery spend by the
-- conformed delivery customer (a member's id when the phone matched).
with spend as (
    select 'member-' || customer_id as customer_ref, net_amount as pos_net, 0 as delivery_net
    from fct_sales_line
    where order_status = 'completed' and customer_id <> -1
    union all
    select
        coalesce('member-' || customer_id, 'partner-' || partner_customer_id) as customer_ref,
        0 as pos_net,
        net_amount as delivery_net
    from fct_delivery_line
    where order_status = 'completed'
),

names as (
    select 'member-' || customer_id as customer_ref, full_name
    from dim_customer
    where is_current and customer_id <> -1
    union all
    select 'partner-' || partner_customer_id, full_name
    from dim_delivery_customer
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
