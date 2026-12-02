-- Q06 on the 3NF core. Price changes are records of product_price_history; the price in
-- effect at each sale is the record whose interval covers the order time.
with changes as (
    select
        product_key,
        eff_from as changed_at,
        lag(list_price) over (partition by product_key order by eff_from) as old_price,
        list_price as new_price
    from product_price_history
    qualify old_price is not null and old_price <> new_price
),

sold as (
    select l.product_key, l.quantity, l.unit_price, o.ordered_at, h.list_price as price_in_effect
    from order_line as l
    inner join sales_order as o on o.order_key = l.order_key
    inner join product_price_history as h
        on h.product_key = l.product_key
        and o.ordered_at >= h.eff_from and o.ordered_at < h.eff_to
    where l.is_current and o.is_current and o.status = 'completed'
)

select
    p.product_id,
    c.changed_at,
    c.old_price,
    c.new_price,
    coalesce(sum(s.quantity) filter (
        where s.ordered_at >= c.changed_at - interval 14 day and s.ordered_at < c.changed_at
    ), 0) as units_before,
    coalesce(sum(s.quantity) filter (
        where s.ordered_at >= c.changed_at and s.ordered_at < c.changed_at + interval 14 day
    ), 0) as units_after,
    avg(case when s.unit_price = s.price_in_effect then 1.0 else 0.0 end) filter (
        where s.ordered_at >= c.changed_at and s.ordered_at < c.changed_at + interval 14 day
    ) as at_list_share_after
from changes as c
inner join product as p on p.product_key = c.product_key
left join sold as s on s.product_key = c.product_key
group by p.product_id, c.changed_at, c.old_price, c.new_price
