-- Q05 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- Q05 on the Kimball star: province is flattened into dim_customer. As-was through the
-- version key on the fact, as-is through the durable customer id and the current row.
select
    'at_order' as perspective,
    coalesce(c.province_code, 'GUEST') as province_code,
    coalesce(c.province_name, 'Guest') as province_name,
    sum(f.net_amount) as net_revenue
from fct_sales_line as f
inner join dim_customer as c on c.customer_key = f.customer_key
where f.order_status = 'completed'
group by 2, 3

union all

select
    'current' as perspective,
    coalesce(c.province_code, 'GUEST') as province_code,
    coalesce(c.province_name, 'Guest') as province_name,
    sum(f.net_amount) as net_revenue
from fct_sales_line as f
inner join dim_customer as c on c.customer_id = f.customer_id and c.is_current
where f.order_status = 'completed'
group by 2, 3
