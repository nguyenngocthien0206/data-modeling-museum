-- Q05 on the OBT intermediate layer: member versions carry the province of their ward.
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
),

tagged as (
    select
        n.net,
        coalesce(v_then.province_code, 'GUEST') as code_at_order,
        coalesce(v_then.province_name, 'Guest') as name_at_order,
        coalesce(v_now.province_code, 'GUEST') as code_current,
        coalesce(v_now.province_name, 'Guest') as name_current
    from order_net as n
    left join int_customer_versions as v_then
        on v_then.customer_id = n.customer_id
        and n.ordered_at >= v_then.valid_from and n.ordered_at < v_then.valid_to
    left join int_customer_versions as v_now
        on v_now.customer_id = n.customer_id and v_now.is_current
)

select
    'at_order' as perspective,
    code_at_order as province_code,
    name_at_order as province_name,
    sum(net) as net_revenue
from tagged
group by code_at_order, name_at_order

union all

select
    'current' as perspective,
    code_current as province_code,
    name_current as province_name,
    sum(net) as net_revenue
from tagged
group by code_current, name_current
