-- Q03 reference answer, straight from the raw landing (no staging, no model).
with orders as (
    select *
    from landing_sales_order
    qualify row_number() over (
        partition by order_id order by _load_date desc, updated_at desc
    ) = 1
),

lines as (
    select *
    from landing_order_line
    qualify row_number() over (
        partition by order_id, line_no order by _load_date desc, updated_at desc
    ) = 1
),

promotions as (
    select *
    from landing_order_promotion
    qualify row_number() over (
        partition by order_id, promotion_id order by _load_date desc, updated_at desc
    ) = 1
),

gross as (
    select order_id, sum(line_amount) as amount
    from lines
    group by order_id
),

discount as (
    select order_id, sum(discount_amount) as amount
    from promotions
    group by order_id
),

promoted_orders as (
    select o.order_id, g.amount as gross, d.amount as discount
    from orders as o
    inner join gross as g on g.order_id = o.order_id
    inner join discount as d on d.order_id = o.order_id
    where o.status = 'completed'
)

select
    p.promotion_id,
    count(*) as orders_applied,
    cast(sum(p.discount_amount) as bigint) as total_discount,
    cast(sum(po.gross) as bigint) as gross_revenue,
    cast(sum(po.gross - po.discount) as bigint) as net_revenue
from promotions as p
inner join promoted_orders as po on po.order_id = p.order_id
group by p.promotion_id

union all

select
    -1 as promotion_id,
    count(*) as orders_applied,
    cast(sum(discount) as bigint) as total_discount,
    cast(sum(gross) as bigint) as gross_revenue,
    cast(sum(gross - discount) as bigint) as net_revenue
from promoted_orders

order by promotion_id
