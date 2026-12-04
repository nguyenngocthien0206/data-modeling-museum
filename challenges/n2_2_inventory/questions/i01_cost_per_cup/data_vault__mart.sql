-- i01 on the Data Vault information mart: the same star shape as Kimball, so this SQL is
-- the same as the Kimball answer. Notes from the Kimball file:
-- i01 on the Kimball star: drill across. Cups come from the sales fact, their ingredient
-- cost from the inventory fact; each is summed to store and month on the conformed
-- dimensions, then the two results are joined.
with cups as (
    select f.store_id, d.month_start, sum(f.quantity) as cups
    from fct_sales_line as f
    inner join dim_date as d on d.date_key = f.date_key
    inner join dim_product as p on p.product_key = f.product_key
    where f.order_status = 'completed' and p.category_id <> 4 and d.calendar_date >= date '2025-07-01'
    group by f.store_id, d.month_start
),

cost as (
    select t.store_id, d.month_start, sum(t.cost_amount) as cost_of_goods
    from fct_inventory_transaction as t
    inner join dim_date as d on d.date_key = t.date_key
    inner join dim_product as p on p.product_key = t.product_key
    where t.movement_type = 'sale' and p.category_id <> 4
    group by t.store_id, d.month_start
)

select
    c.store_id,
    c.month_start,
    c.cups,
    k.cost_of_goods,
    k.cost_of_goods / c.cups as cost_per_cup
from cups as c
inner join cost as k on k.store_id = c.store_id and k.month_start = c.month_start
