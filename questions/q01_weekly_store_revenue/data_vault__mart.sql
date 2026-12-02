-- Q01 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- Q01 on the Kimball star: net revenue per store per ISO week.
select
    f.store_id,
    d.week_start,
    sum(f.net_amount) as net_revenue
from fct_sales_line as f
inner join dim_date as d on d.date_key = f.date_key
where f.order_status = 'completed'
group by f.store_id, d.week_start
