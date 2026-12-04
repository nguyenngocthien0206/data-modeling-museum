-- i03 on the OBT intermediate layer: net revenue per line (order discount allocated,
-- largest remainder) and the line's ingredient cost from the stock events and cost blocks.
with lines as (
    select
        l.order_id,
        l.line_no,
        l.product_id,
        l.ordered_at,
        l.quantity,
        l.line_amount,
        coalesce(p.order_discount, 0) as discount,
        sum(l.line_amount) over (partition by l.order_id) as order_gross
    from int_order_lines as l
    left join int_order_promotions as p on p.order_id = l.order_id
    where l.status = 'completed' and l.ordered_at >= date '2025-07-01'
),

net as (
    select
        *,
        line_amount - (discount * line_amount) // order_gross
        - case
            when row_number() over (
                partition by order_id
                order by (discount * line_amount) % order_gross desc, line_no
            ) <= discount - sum((discount * line_amount) // order_gross)
                over (partition by order_id)
            then 1 else 0
        end as net_amount
    from lines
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
),

per_month as (
    select
        n.product_id,
        cast(date_trunc('month', n.ordered_at) as date) as month_start,
        sum(n.quantity) as units,
        sum(n.net_amount) as net_revenue,
        sum(coalesce(c.cost, 0)) as cost_of_goods
    from net as n
    left join line_cost as c on c.order_id = n.order_id and c.line_no = n.line_no
    group by n.product_id, month_start
)

select
    product_id,
    month_start,
    units,
    net_revenue,
    cost_of_goods,
    net_revenue - cost_of_goods as gross_margin,
    (net_revenue - cost_of_goods) / nullif(net_revenue, 0) as margin_share
from per_month
