-- Q01 on the 3NF core (EDW): current versions of orders, lines and order promotions,
-- order net computed from the normalized transactions, store id from the store entity.
with gross as (
    select order_key, sum(line_amount) as amount
    from order_line
    where is_current
    group by order_key
),

discount as (
    select order_key, sum(discount_amount) as amount
    from order_promotion
    where is_current
    group by order_key
)

select
    s.store_id,
    cast(date_trunc('week', o.ordered_at) as date) as week_start,
    sum(g.amount - coalesce(d.amount, 0)) as net_revenue
from sales_order as o
inner join store as s on s.store_key = o.store_key
inner join gross as g on g.order_key = o.order_key
left join discount as d on d.order_key = o.order_key
where o.is_current and o.status = 'completed'
group by s.store_id, week_start
