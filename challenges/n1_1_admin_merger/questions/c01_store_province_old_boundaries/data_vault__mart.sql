-- c01 on the Data Vault information mart: the same SQL as on the Kimball star.
select
    s.province_code_pre_2025 as province_code,
    s.province_name_pre_2025 as province_name,
    sum(f.net_amount) as net_revenue
from fct_sales_line as f
inner join dim_store as s on s.store_key = f.store_key
where f.order_status = 'completed'
group by 1, 2
