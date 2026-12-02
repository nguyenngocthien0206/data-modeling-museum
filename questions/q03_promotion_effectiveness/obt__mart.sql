-- Q03 on obt_sales. The promotions list is unnested per line for the impact view (each
-- line counts once per promotion of its order); a promotion's own discount is order-level,
-- so it is summed on the order's first line only. The check row reads the lines alone.
with per_promotion as (
    select
        order_id,
        is_order_first_line,
        gross_amount,
        net_amount,
        unnest(order_promotions) as promotion
    from obt_sales
    where order_status = 'completed' and order_promotions is not null
)

select
    promotion.promotion_id as promotion_id,
    count(distinct order_id) as orders_applied,
    sum(promotion.discount_amount) filter (where is_order_first_line) as total_discount,
    sum(gross_amount) as gross_revenue,
    sum(net_amount) as net_revenue
from per_promotion
group by promotion.promotion_id

union all

select
    -1 as promotion_id,
    count(distinct order_id) as orders_applied,
    sum(discount_amount) as total_discount,
    sum(gross_amount) as gross_revenue,
    sum(net_amount) as net_revenue
from obt_sales
where order_status = 'completed' and order_promotions is not null
