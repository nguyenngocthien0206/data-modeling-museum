-- Q08 on obt_sales: channel share of net revenue per store and month.
with monthly as (
    select store_id, order_month_start as month_start, channel_code, sum(net_amount) as net_revenue
    from obt_sales
    where order_status = 'completed' and sales_source = 'pos'
    group by store_id, order_month_start, channel_code
)

select
    store_id,
    month_start,
    channel_code,
    net_revenue,
    net_revenue / sum(net_revenue) over (partition by store_id, month_start) as revenue_share
from monthly
