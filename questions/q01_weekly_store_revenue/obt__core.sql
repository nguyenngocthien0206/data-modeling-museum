-- Q01 on the OBT intermediate layer: order net from the corrected lines and the order's
-- promotion total.
with order_net as (
    select
        l.order_id,
        any_value(l.store_id) as store_id,
        any_value(l.customer_id) as customer_id,
        any_value(l.cashier_employee_id) as cashier_employee_id,
        any_value(l.channel_code) as channel_code,
        any_value(l.ordered_at) as ordered_at,
        sum(l.line_amount) - coalesce(any_value(p.order_discount), 0) as net
    from int_order_lines as l
    left join int_order_promotions as p on p.order_id = l.order_id
    where l.status = 'completed'
    group by l.order_id
)

select
    store_id,
    cast(date_trunc('week', ordered_at) as date) as week_start,
    sum(net) as net_revenue
from order_net
group by store_id, week_start
