-- c01 on obt_sales: the boundary column is on every row.
select
    store_province_code_pre_2025 as province_code,
    store_province_name_pre_2025 as province_name,
    sum(net_amount) as net_revenue
from obt_sales
where order_status = 'completed'
group by 1, 2
