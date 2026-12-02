-- Q01 on the Kimball star: net revenue per store per ISO week.
select
    f.store_id,
    d.week_start,
    sum(f.net_amount) as net_revenue
from fct_sales_line as f
inner join dim_date as d on d.date_key = f.date_key
where f.order_status = 'completed'
group by f.store_id, d.week_start
