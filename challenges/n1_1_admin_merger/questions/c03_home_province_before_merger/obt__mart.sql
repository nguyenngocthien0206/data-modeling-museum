-- c03 on obt_sales: the as-was province column, orders before the merger only.
select
    coalesce(customer_province_code_at_order, 'GUEST') as province_code,
    coalesce(customer_province_name_at_order, 'Guest') as province_name,
    sum(net_amount) as net_revenue
from obt_sales
where order_status = 'completed' and ordered_at < timestamp '2025-07-01 00:00:00'
group by 1, 2
