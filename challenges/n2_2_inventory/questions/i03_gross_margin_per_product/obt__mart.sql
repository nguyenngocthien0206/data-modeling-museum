-- i03 on the OBT wide table: net revenue and ingredient cost are both on the sales rows.
select
    product_id,
    order_month_start as month_start,
    sum(quantity) as units,
    sum(net_amount) as net_revenue,
    sum(coalesce(cost_of_goods, 0)) as cost_of_goods,
    sum(net_amount) - sum(coalesce(cost_of_goods, 0)) as gross_margin,
    (sum(net_amount) - sum(coalesce(cost_of_goods, 0))) / nullif(sum(net_amount), 0) as margin_share
from obt_sales
where order_status = 'completed' and ordered_at >= date '2025-07-01'
group by product_id, order_month_start
