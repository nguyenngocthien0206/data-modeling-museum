-- Q03 on the 3NF core. order_promotion is the many-to-many association itself, so the
-- discount of each promotion is read directly; order gross and net are computed once per
-- order and joined to every promotion of that order (the impact view).
with gross as (
    select order_key, sum(line_amount) as amount
    from order_line
    where is_current
    group by order_key
),

applied as (
    select op.order_key, op.promotion_key, op.discount_amount
    from order_promotion as op
    inner join sales_order as o on o.order_key = op.order_key
    where op.is_current and o.is_current and o.status = 'completed'
),

promoted_orders as (
    select a.order_key, g.amount as gross, g.amount - sum(a.discount_amount) as net
    from applied as a
    inner join gross as g on g.order_key = a.order_key
    group by a.order_key, g.amount
)

select
    p.promotion_id,
    count(distinct a.order_key) as orders_applied,
    sum(a.discount_amount) as total_discount,
    sum(po.gross) as gross_revenue,
    sum(po.net) as net_revenue
from applied as a
inner join promotion as p on p.promotion_key = a.promotion_key
inner join promoted_orders as po on po.order_key = a.order_key
group by p.promotion_id

union all

select
    -1 as promotion_id,
    count(*) as orders_applied,
    sum(gross - net) as total_discount,
    sum(gross) as gross_revenue,
    sum(net) as net_revenue
from promoted_orders
