-- c01 on the Kimball star: the store version on each fact row carries the province under
-- the boundaries before the merger.
select
    s.province_code_pre_2025 as province_code,
    s.province_name_pre_2025 as province_name,
    sum(f.net_amount) as net_revenue
from fct_sales_line as f
inner join dim_store as s on s.store_key = f.store_key
where f.order_status = 'completed'
group by 1, 2
