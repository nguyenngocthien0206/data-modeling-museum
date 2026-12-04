-- i03 on the Data Vault information mart: the same star shape as Kimball, so this SQL is
-- the same as the Kimball answer. Notes from the Kimball file:
-- i03 on the Kimball star: drill across. Net revenue from the sales fact and ingredient cost
-- from the inventory fact, each summed to product and month, then joined.
with revenue as (
    select f.product_id, d.month_start, sum(f.quantity) as units, sum(f.net_amount) as net_revenue
    from fct_sales_line as f
    inner join dim_date as d on d.date_key = f.date_key
    where f.order_status = 'completed' and d.calendar_date >= date '2025-07-01'
    group by f.product_id, d.month_start
),

cost as (
    select t.product_id, d.month_start, sum(t.cost_amount) as cost_of_goods
    from fct_inventory_transaction as t
    inner join dim_date as d on d.date_key = t.date_key
    where t.movement_type = 'sale'
    group by t.product_id, d.month_start
)

select
    r.product_id,
    r.month_start,
    r.units,
    r.net_revenue,
    coalesce(k.cost_of_goods, 0) as cost_of_goods,
    r.net_revenue - coalesce(k.cost_of_goods, 0) as gross_margin,
    (r.net_revenue - coalesce(k.cost_of_goods, 0)) / nullif(r.net_revenue, 0) as margin_share
from revenue as r
left join cost as k on k.product_id = r.product_id and k.month_start = r.month_start
