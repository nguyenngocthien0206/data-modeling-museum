-- Q05 on obt_sales: the province at order time and the current one are both columns.
select
    'at_order' as perspective,
    coalesce(customer_province_code_at_order, 'GUEST') as province_code,
    coalesce(customer_province_name_at_order, 'Guest') as province_name,
    sum(net_amount) as net_revenue
from obt_sales
where order_status = 'completed' and sales_source = 'pos'
group by 2, 3

union all

select
    'current' as perspective,
    coalesce(customer_province_code_current, 'GUEST') as province_code,
    coalesce(customer_province_name_current, 'Guest') as province_name,
    sum(net_amount) as net_revenue
from obt_sales
where order_status = 'completed' and sales_source = 'pos'
group by 2, 3
