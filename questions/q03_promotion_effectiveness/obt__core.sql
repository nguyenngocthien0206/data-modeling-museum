-- Q03 on the OBT intermediate layer: one row per promoted order with its promotions as a
-- list; unnesting it gives each promotion's own discount, joined to the order's gross.
with order_gross as (
    select order_id, sum(line_amount) as gross
    from int_order_lines
    where status = 'completed'
    group by order_id
),

promoted as (
    select p.order_id, g.gross, g.gross - p.order_discount as net, p.promotions
    from int_order_promotions as p
    inner join order_gross as g on g.order_id = p.order_id
),

applied as (
    select order_id, gross, net, unnest(promotions) as promotion
    from promoted
)

select
    promotion.promotion_id as promotion_id,
    count(distinct order_id) as orders_applied,
    sum(promotion.discount_amount) as total_discount,
    sum(gross) as gross_revenue,
    sum(net) as net_revenue
from applied
group by promotion.promotion_id

union all

select
    -1 as promotion_id,
    count(*) as orders_applied,
    sum(gross - net) as total_discount,
    sum(gross) as gross_revenue,
    sum(net) as net_revenue
from promoted
