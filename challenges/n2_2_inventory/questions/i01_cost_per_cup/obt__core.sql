-- i01 on the OBT intermediate layer: recipe use of each line from the stock events, valued
-- with the moving average cost block; cups from the corrected order lines.
with drinks as (
    select l.order_id, l.line_no, l.store_id, l.ordered_at, l.quantity
    from int_order_lines as l
    inner join int_product_versions as p on p.product_id = l.product_id and p.is_current
    where l.status = 'completed' and l.ordered_at >= date '2025-07-01' and p.category_name <> 'Bánh'
),

line_cost as (
    select e.order_id, e.line_no, sum(e.quantity * c.average_cost) as cost
    from int_stock_events as e
    inner join int_ingredient_costs as c
        on c.store_id = e.store_id
        and c.ingredient_id = e.ingredient_id
        and e.event_at >= c.valid_from
        and e.event_at < c.valid_to
    where e.event_type = 'sale'
    group by e.order_id, e.line_no
)

select
    d.store_id,
    cast(date_trunc('month', d.ordered_at) as date) as month_start,
    sum(d.quantity) as cups,
    sum(c.cost) as cost_of_goods,
    sum(c.cost) / sum(d.quantity) as cost_per_cup
from drinks as d
inner join line_cost as c on c.order_id = d.order_id and c.line_no = d.line_no
group by d.store_id, month_start
