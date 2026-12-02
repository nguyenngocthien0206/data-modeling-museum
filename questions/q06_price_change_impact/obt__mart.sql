-- Q06 on obt_sales. Each row carries the price version in effect (price, since when, and
-- the price it replaced), so the changes are the distinct versions that replaced a price.
-- A price version that never sold would be invisible here (a limit of a sales-only table).
with changes as (
    select distinct
        product_id,
        list_price_at_order_since as changed_at,
        list_price_at_order_replaced as old_price,
        list_price_at_order as new_price
    from obt_sales
    where list_price_at_order_replaced is not null
      and list_price_at_order_replaced <> list_price_at_order
),

sold as (
    select product_id, quantity, unit_price, ordered_at, list_price_at_order
    from obt_sales
    where order_status = 'completed'
)

select
    c.product_id,
    c.changed_at,
    c.old_price,
    c.new_price,
    coalesce(sum(s.quantity) filter (
        where s.ordered_at >= c.changed_at - interval 14 day and s.ordered_at < c.changed_at
    ), 0) as units_before,
    coalesce(sum(s.quantity) filter (
        where s.ordered_at >= c.changed_at and s.ordered_at < c.changed_at + interval 14 day
    ), 0) as units_after,
    avg(case when s.unit_price = s.list_price_at_order then 1.0 else 0.0 end) filter (
        where s.ordered_at >= c.changed_at and s.ordered_at < c.changed_at + interval 14 day
    ) as at_list_share_after
from changes as c
left join sold as s on s.product_id = c.product_id
group by c.product_id, c.changed_at, c.old_price, c.new_price
