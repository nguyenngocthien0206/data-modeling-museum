-- c02 on the OBT intermediate layer: order net from the corrected lines, the store's
-- province after the merger from its current store version.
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
    s.province_code_post_2025 as province_code,
    s.province_name_post_2025 as province_name,
    sum(n.net) as net_revenue
from order_net as n
inner join int_store_versions as s on s.store_id = n.store_id and s.is_current
group by 1, 2
