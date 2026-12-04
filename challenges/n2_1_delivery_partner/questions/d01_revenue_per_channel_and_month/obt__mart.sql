-- d01 on obt_sales: both sources are rows of the same wide table.
select order_month_start as month_start, channel_code, sum(net_amount) as net_revenue
from obt_sales
where order_status = 'completed'
group by order_month_start, channel_code
