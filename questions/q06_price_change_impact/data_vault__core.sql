-- Q06 on the Data Vault core. Each row of the price satellite after the first is a price
-- change, at the business time it carries; the price in effect at a sale is the row whose
-- derived interval covers the order time.
with prices as (
    select
        product_hk,
        list_price,
        updated_at as valid_from,
        lead(updated_at) over (partition by product_hk order by load_date) as valid_to,
        lag(list_price) over (partition by product_hk order by load_date) as old_price
    from sat_product_price
    where product_hk <> '00000000000000000000000000000000'
),

changes as (
    select product_hk, valid_from as changed_at, old_price, list_price as new_price
    from prices
    where old_price is not null and old_price <> list_price
),

orders as (
    select order_hk, ordered_at, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

lines as (
    select order_line_hk, quantity, unit_price
    from sat_order_line
    qualify row_number() over (partition by order_line_hk order by load_date desc) = 1
),

sold as (
    select b.product_hk, li.quantity, li.unit_price, o.ordered_at, p.list_price as price_in_effect
    from bridge_order_line as b
    inner join lines as li on li.order_line_hk = b.order_line_hk
    inner join orders as o on o.order_hk = b.order_hk
    inner join prices as p
        on p.product_hk = b.product_hk
        and o.ordered_at >= p.valid_from
        and (p.valid_to is null or o.ordered_at < p.valid_to)
    where o.status = 'completed'
)

select
    hp.product_id,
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
inner join hub_product as hp on hp.product_hk = c.product_hk
left join sold as s on s.product_hk = c.product_hk
group by hp.product_id, c.changed_at, c.old_price, c.new_price
