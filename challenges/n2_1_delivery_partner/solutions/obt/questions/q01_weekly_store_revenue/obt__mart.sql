-- Q01 on obt_sales: every column is on the row, so no join at all.
select
    store_id,
    order_week_start as week_start,
    sum(net_amount) as net_revenue
from obt_sales
where order_status = 'completed' and sales_source = 'pos'
group by store_id, order_week_start
