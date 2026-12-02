-- Q08 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- Q08 on the Kimball star: channel share of net revenue per store per month.
with monthly as (
    select
        f.store_id,
        d.month_start,
        ch.channel_code,
        sum(f.net_amount) as net_revenue
    from fct_sales_line as f
    inner join dim_date as d on d.date_key = f.date_key
    inner join dim_channel as ch on ch.channel_key = f.channel_key
    where f.order_status = 'completed'
    group by f.store_id, d.month_start, ch.channel_code
)

select
    store_id,
    month_start,
    channel_code,
    net_revenue,
    net_revenue / sum(net_revenue) over (partition by store_id, month_start) as revenue_share
from monthly
