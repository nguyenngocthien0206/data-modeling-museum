-- i03 reference answer, straight from the raw landing.
with recursive orders as (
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

-- Every movement on the books, with a running total per store and ingredient.
ledger as (
    select store_id, ingredient_id, moved_at, sum(quantity) as quantity
    from (
        select store_id, ingredient_id, received_at as moved_at, quantity from receipts
        union all
        select store_id, ingredient_id, ordered_at, -quantity from used
        union all
        select store_id, ingredient_id, wasted_at, -quantity from waste
    )
    group by store_id, ingredient_id, moved_at
),

running as (
    select
        *,
        sum(quantity) over (partition by store_id, ingredient_id order by moved_at) as total
    from ledger
),

-- The quantity on the books just before each receipt: the latest count before it, plus
-- every movement after that count and before the receipt.
receipt_book as (
    select
        r.goods_receipt_id,
        r.store_id,
        r.ingredient_id,
        r.received_at,
        r.quantity,
        r.unit_cost,
        coalesce(c.counted_quantity, 0) + coalesce(b.total, 0) - coalesce(a.total, 0) as book
    from receipts as r
    asof left join counts as c
        on c.store_id = r.store_id
        and c.ingredient_id = r.ingredient_id
        and r.received_at > c.counted_at
    asof left join running as b
        on b.store_id = r.store_id
        and b.ingredient_id = r.ingredient_id
        and r.received_at > b.moved_at
    asof left join running as a
        on a.store_id = r.store_id
        and a.ingredient_id = r.ingredient_id
        and c.counted_at >= a.moved_at
),

numbered as (
    select
        *,
        row_number() over (
            partition by store_id, ingredient_id order by received_at, goods_receipt_id
        ) as n
    from receipt_book
),

-- Moving average cost: it changes only at a receipt.
average_cost (store_id, ingredient_id, n, received_at, average) as (
    select
        store_id,
        ingredient_id,
        n,
        received_at,
        cast(round(cast(quantity * unit_cost as double) / (book + quantity), 4) as decimal(18, 4))
    from numbered
    where n = 1
    union all
    select
        x.store_id,
        x.ingredient_id,
        x.n,
        x.received_at,
        cast(round(
            cast(x.book * a.average + x.quantity * x.unit_cost as double) / (x.book + x.quantity), 4
        ) as decimal(18, 4))
    from average_cost as a
    inner join numbered as x
        on x.store_id = a.store_id and x.ingredient_id = a.ingredient_id and x.n = a.n + 1
),

line_cost as (
    select u.order_id, u.line_no, sum(u.quantity * coalesce(a.average, 0)) as cost
    from used as u
    asof left join average_cost as a
        on a.store_id = u.store_id
        and a.ingredient_id = u.ingredient_id
        and u.ordered_at >= a.received_at
    group by u.order_id, u.line_no
),

promotions as (
    select *
    from landing_order_promotion
    qualify row_number() over (
        partition by order_id, promotion_id order by _load_date desc, updated_at desc
    ) = 1
),

-- Order discounts allocated to lines by line_amount, largest remainder first.
with_order as (
    select
        l.order_id,
        l.line_no,
        l.line_amount,
        coalesce(d.discount, 0) as discount,
        sum(l.line_amount) over (partition by l.order_id) as order_gross
    from lines as l
    inner join orders as o on o.order_id = l.order_id
    left join (
        select order_id, sum(discount_amount) as discount from promotions group by order_id
    ) as d on d.order_id = l.order_id
    where o.status = 'completed' and o.ordered_at >= date '2025-07-01'
),

net as (
    select
        order_id,
        line_no,
        line_amount - (discount * line_amount) // order_gross
        - case
            when row_number() over (
                partition by order_id
                order by (discount * line_amount) % order_gross desc, line_no
            ) <= discount - sum((discount * line_amount) // order_gross)
                over (partition by order_id)
            then 1 else 0
        end as net_amount
    from with_order
),

per_month as (
    select
        s.product_id,
        cast(date_trunc('month', s.ordered_at) as date) as month_start,
        sum(s.quantity) as units,
        sum(n.net_amount) as net_revenue,
        sum(coalesce(c.cost, 0)) as cost_of_goods
    from sold as s
    inner join net as n on n.order_id = s.order_id and n.line_no = s.line_no
    left join line_cost as c on c.order_id = s.order_id and c.line_no = s.line_no
    group by s.product_id, month_start
)

select
    product_id,
    month_start,
    cast(units as bigint) as units,
    cast(net_revenue as bigint) as net_revenue,
    cost_of_goods,
    net_revenue - cost_of_goods as gross_margin,
    (net_revenue - cost_of_goods) / nullif(net_revenue, 0) as margin_share
from per_month
order by product_id, month_start
