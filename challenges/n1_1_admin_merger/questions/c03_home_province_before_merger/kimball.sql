-- c03 on the Kimball star: Q05's as-was half, restricted to orders before the merger.
select
    coalesce(c.province_code, 'GUEST') as province_code,
    coalesce(c.province_name, 'Guest') as province_name,
    sum(f.net_amount) as net_revenue
from fct_sales_line as f
inner join dim_customer as c on c.customer_key = f.customer_key
where f.order_status = 'completed' and f.ordered_at < timestamp '2025-07-01 00:00:00'
group by 1, 2
