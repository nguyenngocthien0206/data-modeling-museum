-- c02 on the Kimball star: the same store versions, the province under the new boundaries.
select
    s.province_code_post_2025 as province_code,
    s.province_name_post_2025 as province_name,
    sum(f.net_amount) as net_revenue
from fct_sales_line as f
inner join dim_store as s on s.store_key = f.store_key
where f.order_status = 'completed'
group by 1, 2
