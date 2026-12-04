-- i01 on the OBT wide table: the cups and their ingredient cost are both on the sales rows.
select
    store_id,
    order_month_start as month_start,
    sum(quantity) as cups,
    sum(cost_of_goods) as cost_of_goods,
    sum(cost_of_goods) / sum(quantity) as cost_per_cup
from obt_sales
where order_status = 'completed' and ordered_at >= date '2025-07-01' and category_name <> 'Bánh'
group by store_id, order_month_start
