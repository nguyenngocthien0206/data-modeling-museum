-- c03 on the OBT intermediate layer: the member version in effect at the order time carries
-- the province of its ward; orders before the merger only.
with order_net as (
    select
        l.order_id,
        any_value(l.store_id) as store_id,
        any_value(l.customer_id) as customer_id,
        any_value(l.ordered_at) as ordered_at,
        sum(l.line_amount) - coalesce(any_value(p.order_discount), 0) as net
    from int_order_lines as l
    left join int_order_promotions as p on p.order_id = l.order_id
    where l.status = 'completed'
    group by l.order_id
)

select
    coalesce(v.province_code, 'GUEST') as province_code,
    coalesce(v.province_name, 'Guest') as province_name,
    sum(n.net) as net_revenue
from order_net as n
left join int_customer_versions as v
    on v.customer_id = n.customer_id
    and n.ordered_at >= v.valid_from and n.ordered_at < v.valid_to
where n.ordered_at < timestamp '2025-07-01 00:00:00'
group by 1, 2
