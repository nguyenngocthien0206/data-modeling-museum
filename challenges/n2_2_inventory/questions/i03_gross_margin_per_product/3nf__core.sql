-- i03 on the 3NF core: net revenue per line (order discounts allocated, largest remainder)
-- and the ingredient cost per line, derived as in i01, summed per product and month.
with recursive
stores as (
    select store_key, store_id from store
),

ingredients as (
    select ingredient_key, ingredient_id from ingredient
),

sold as (
    select o.order_key, l.line_no, o.ordered_at, s.store_id, l.product_key, l.quantity
    from order_line as l
    inner join sales_order as o on o.order_key = l.order_key and o.is_current
    inner join stores as s on s.store_key = o.store_key
    where l.is_current and o.status = 'completed' and o.ordered_at >= date '2025-07-01'
),

-- The recipe of a product on a day: its rows with the latest effective_from up to that day.
recipe_in_effect as (
    select s.order_key, s.line_no, max(r.effective_from) as effective_from
    from sold as s
    inner join recipe as r
        on r.product_key = s.product_key and r.effective_from <= cast(s.ordered_at as date)
    group by s.order_key, s.line_no
),

used as (
    select
        s.store_id,
        s.ordered_at,
        s.order_key,
        s.line_no,
        i.ingredient_id,
        s.quantity * r.quantity as quantity
    from sold as s
    inner join recipe_in_effect as e on e.order_key = s.order_key and e.line_no = s.line_no
    inner join recipe as r on r.product_key = s.product_key and r.effective_from = e.effective_from
    inner join ingredients as i on i.ingredient_key = r.ingredient_key
),

receipts as (
    select r.goods_receipt_id, s.store_id, i.ingredient_id, r.received_at, r.quantity, r.unit_cost
    from goods_receipt as r
    inner join stores as s on s.store_key = r.store_key
    inner join ingredients as i on i.ingredient_key = r.ingredient_key
    where r.is_current
),

counts as (
    select s.store_id, i.ingredient_id, c.counted_at, c.counted_quantity
    from stock_count as c
    inner join stores as s on s.store_key = c.store_key
    inner join ingredients as i on i.ingredient_key = c.ingredient_key
),

wasted as (
    select s.store_id, i.ingredient_id, w.wasted_at, w.quantity
    from waste as w
    inner join stores as s on s.store_key = w.store_key
    inner join ingredients as i on i.ingredient_key = w.ingredient_key
)
,

-- Every movement on the books, with a running total per store and ingredient.
ledger as (
    select store_id, ingredient_id, moved_at, sum(quantity) as quantity
    from (
        select store_id, ingredient_id, received_at as moved_at, quantity from receipts
        union all
        select store_id, ingredient_id, ordered_at, -quantity from used
        union all
        select store_id, ingredient_id, wasted_at, -quantity from wasted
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
-- every movement after that count.
receipt_book as (
    select
        r.store_id,
        r.ingredient_id,
        r.received_at,
        r.quantity,
        r.unit_cost,
        coalesce(c.counted_quantity, 0) + coalesce(b.total, 0) - coalesce(a.total, 0) as book,
        row_number() over (
            partition by r.store_id, r.ingredient_id order by r.received_at, r.goods_receipt_id
        ) as n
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

-- Moving average cost: it changes only at a receipt.
average_cost (store_id, ingredient_id, n, received_at, average) as (
    select
        store_id,
        ingredient_id,
        n,
        received_at,
        cast(round(cast(quantity * unit_cost as double) / (book + quantity), 4) as decimal(18, 4))
    from receipt_book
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
    inner join receipt_book as x
        on x.store_id = a.store_id and x.ingredient_id = a.ingredient_id and x.n = a.n + 1
),

line_cost as (
    select u.order_key, u.line_no, sum(u.quantity * coalesce(a.average, 0)) as cost
    from used as u
    asof left join average_cost as a
        on a.store_id = u.store_id
        and a.ingredient_id = u.ingredient_id
        and u.ordered_at >= a.received_at
    group by u.order_key, u.line_no
)
,

discount as (
    select order_key, sum(discount_amount) as discount
    from order_promotion
    where is_current
    group by order_key
),

with_order as (
    select
        s.order_key,
        s.line_no,
        l.line_amount,
        coalesce(d.discount, 0) as discount,
        sum(l.line_amount) over (partition by s.order_key) as order_gross
    from sold as s
    inner join order_line as l
        on l.order_key = s.order_key and l.line_no = s.line_no and l.is_current
    left join discount as d on d.order_key = s.order_key
),

net as (
    select
        order_key,
        line_no,
        line_amount - (discount * line_amount) // order_gross
        - case
            when row_number() over (
                partition by order_key
                order by (discount * line_amount) % order_gross desc, line_no
            ) <= discount - sum((discount * line_amount) // order_gross)
                over (partition by order_key)
            then 1 else 0
        end as net_amount
    from with_order
),

per_month as (
    select
        p.product_id,
        cast(date_trunc('month', s.ordered_at) as date) as month_start,
        sum(s.quantity) as units,
        sum(n.net_amount) as net_revenue,
        sum(coalesce(c.cost, 0)) as cost_of_goods
    from sold as s
    inner join product as p on p.product_key = s.product_key
    inner join net as n on n.order_key = s.order_key and n.line_no = s.line_no
    left join line_cost as c on c.order_key = s.order_key and c.line_no = s.line_no
    group by p.product_id, month_start
)

select
    product_id,
    month_start,
    units,
    net_revenue,
    cost_of_goods,
    net_revenue - cost_of_goods as gross_margin,
    (net_revenue - cost_of_goods) / nullif(net_revenue, 0) as margin_share
from per_month
