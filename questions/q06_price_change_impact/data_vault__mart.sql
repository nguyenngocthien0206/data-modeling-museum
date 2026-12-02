-- Q06 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- Q06 on the Kimball star. Price changes are dim_product versions; the price in effect at
-- each sale is simply the list price on the version the fact row points to.
with changes as (
    select
        product_id,
        valid_from as changed_at,
        lag(list_price) over (partition by product_id order by version_number) as old_price,
        list_price as new_price
    from dim_product
    qualify old_price is not null and old_price <> new_price
),

sold as (
    select f.product_id, f.quantity, f.unit_price, f.ordered_at, p.list_price as price_in_effect
    from fct_sales_line as f
    inner join dim_product as p on p.product_key = f.product_key
    where f.order_status = 'completed'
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
