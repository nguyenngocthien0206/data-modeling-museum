-- Q06 reference answer, straight from the raw landing (no staging, no model).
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

sold as (
    select l.product_id, l.quantity, l.unit_price, o.ordered_at
    from lines as l
    inner join orders as o on o.order_id = l.order_id
    where o.status = 'completed'
),

product_versions as (
    select
        product_id,
        list_price,
        updated_at as valid_from,
        lead(updated_at) over (partition by product_id order by updated_at, _load_date) as valid_to,
        lag(list_price) over (partition by product_id order by updated_at, _load_date) as previous_price
    from landing_product
),

changes as (
    select product_id, valid_from as changed_at, previous_price as old_price, list_price as new_price
    from product_versions
    where previous_price is not null and previous_price <> list_price
),

priced as (
    select s.*, v.list_price as price_in_effect
    from sold as s
    inner join product_versions as v
        on v.product_id = s.product_id
        and s.ordered_at >= v.valid_from
        and (v.valid_to is null or s.ordered_at < v.valid_to)
)

select
    c.product_id,
    c.changed_at,
    c.old_price,
    c.new_price,
    coalesce(sum(p.quantity) filter (
        where p.ordered_at >= c.changed_at - interval 14 day and p.ordered_at < c.changed_at
    ), 0) as units_before,
    coalesce(sum(p.quantity) filter (
        where p.ordered_at >= c.changed_at and p.ordered_at < c.changed_at + interval 14 day
    ), 0) as units_after,
    avg(case when p.unit_price = p.price_in_effect then 1.0 else 0.0 end) filter (
        where p.ordered_at >= c.changed_at and p.ordered_at < c.changed_at + interval 14 day
    ) as at_list_share_after
from changes as c
left join priced as p on p.product_id = c.product_id
group by c.product_id, c.changed_at, c.old_price, c.new_price
order by c.product_id, c.changed_at
