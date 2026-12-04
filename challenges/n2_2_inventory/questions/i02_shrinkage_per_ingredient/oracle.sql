-- i02 reference answer, straight from the raw landing.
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

recipe as (
    select *
    from landing_recipe
    qualify row_number() over (
        partition by product_id, ingredient_id, effective_from
        order by _load_date desc, updated_at desc
    ) = 1
),

receipts as (
    select *
    from landing_goods_receipt
    qualify row_number() over (
        partition by goods_receipt_id order by _load_date desc, updated_at desc
    ) = 1
),

counts as (
    select *
    from landing_stock_count
    qualify row_number() over (
        partition by store_id, ingredient_id, counted_at order by _load_date desc, updated_at desc
    ) = 1
),

waste as (
    select *
    from landing_waste
    qualify row_number() over (
        partition by waste_id order by _load_date desc, updated_at desc
    ) = 1
),

sold as (
    select o.store_id, o.ordered_at, l.order_id, l.line_no, l.product_id, l.quantity
    from orders as o
    inner join lines as l on l.order_id = o.order_id
    where o.status = 'completed' and o.ordered_at >= date '2025-07-01'
),

-- The recipe of a product on a day: its rows with the latest effective_from up to that day.
recipe_in_effect as (
    select s.order_id, s.line_no, max(r.effective_from) as effective_from
    from sold as s
    inner join recipe as r
        on r.product_id = s.product_id and r.effective_from <= cast(s.ordered_at as date)
    group by s.order_id, s.line_no
),

used as (
    select
        s.store_id,
        s.ordered_at,
        s.order_id,
        s.line_no,
        r.ingredient_id,
        s.quantity * r.quantity as quantity
    from sold as s
    inner join recipe_in_effect as e on e.order_id = s.order_id and e.line_no = s.line_no
    inner join recipe as r on r.product_id = s.product_id and r.effective_from = e.effective_from
),

last_count as (
    select store_id, ingredient_id, counted_at, counted_quantity
    from counts
    qualify row_number() over (
        partition by store_id, ingredient_id order by counted_at desc
    ) = 1
),

before_last as (
    select
        l.store_id,
        l.ingredient_id,
        l.counted_quantity as last_counted,
        (
            select coalesce(sum(r.quantity), 0) from receipts as r
            where r.store_id = l.store_id and r.ingredient_id = l.ingredient_id
                and r.received_at < l.counted_at
        ) as received,
        (
            select coalesce(sum(u.quantity), 0) from used as u
            where u.store_id = l.store_id and u.ingredient_id = l.ingredient_id
                and u.ordered_at < l.counted_at
        ) as used,
        (
            select coalesce(sum(w.quantity), 0) from waste as w
            where w.store_id = l.store_id and w.ingredient_id = l.ingredient_id
                and w.wasted_at < l.counted_at
        ) as wasted
    from last_count as l
)

select
    store_id,
    ingredient_id,
    cast(received as bigint) as received,
    cast(used as bigint) as used,
    cast(wasted as bigint) as wasted,
    cast(last_counted as bigint) as last_counted,
    cast(received - used - wasted - last_counted as bigint) as shrinkage,
    (received - used - wasted - last_counted) / nullif(used, 0) as shrinkage_rate
from before_last
where received > 0
order by store_id, ingredient_id
