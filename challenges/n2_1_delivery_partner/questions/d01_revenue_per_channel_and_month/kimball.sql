-- d01 on the Kimball star: drill across the two sales facts through the conformed date and
-- channel dimensions.
select d.month_start, ch.channel_code, sum(f.net_amount) as net_revenue
from (
    select date_key, channel_key, net_amount from fct_sales_line where order_status = 'completed'
    union all
    select date_key, channel_key, net_amount from fct_delivery_line where order_status = 'completed'
) as f
inner join dim_date as d on d.date_key = f.date_key
inner join dim_channel as ch on ch.channel_key = f.channel_key
group by d.month_start, ch.channel_code
