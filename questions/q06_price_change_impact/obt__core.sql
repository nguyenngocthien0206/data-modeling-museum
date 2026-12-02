-- Q06 on the OBT intermediate layer: product versions are the price changes; the price in
-- effect at a sale is the version whose interval covers the order time.
with changes as (
    select product_id, valid_from as changed_at, previous_list_price as old_price,
        list_price as new_price
    from int_product_versions
    where previous_list_price is not null and previous_list_price <> list_price
),

sold as (
    select l.product_id, l.quantity, l.unit_price, l.ordered_at, v.list_price as price_in_effect
    from int_order_lines as l
    inner join int_product_versions as v
        on v.product_id = l.product_id
        and l.ordered_at >= v.valid_from and l.ordered_at < v.valid_to
    where l.status = 'completed'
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
    avg(case when s.unit_price = s.price_in_effect then 1.0 else 0.0 end) filter (
        where s.ordered_at >= c.changed_at and s.ordered_at < c.changed_at + interval 14 day
    ) as at_list_share_after
from changes as c
left join sold as s on s.product_id = c.product_id
group by c.product_id, c.changed_at, c.old_price, c.new_price
