-- Stock movements at the finest grain (an inventory transaction fact): a goods receipt, the
-- use of one ingredient by one completed order line (through the recipe in effect on the
-- day of the sale), or a waste record. Every movement is valued: a receipt at its purchase
-- cost, a use or a waste at the store's moving average cost of the ingredient at that
-- moment. The average changes at each receipt and depends on the quantity on the books just
-- before it (the latest count plus the movements since). A late sale or a corrected receipt
-- therefore changes every average after it, so the fact is rebuilt in full on every run.
with recursive receipts as (
    select * from {{ ref('stg_goods_receipt') }}
),

used as (
    select
        f.order_id,
        f.line_no,
        f.ordered_at,
        f.store_id,
        f.product_id,
        b.ingredient_id,
        f.quantity * b.quantity as quantity
    from {{ ref('fct_sales_line') }} as f
    inner join {{ ref('bridge_recipe') }} as b
        on b.product_id = f.product_id
        and cast(f.ordered_at as date) >= b.valid_from
        and cast(f.ordered_at as date) < b.valid_to
    where f.order_status = 'completed'
),

waste as (
    select * from {{ ref('stg_waste') }}
),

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
-- every movement after that count.
receipt_book as (
    select
        r.goods_receipt_id,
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
    asof left join {{ ref('stg_stock_count') }} as c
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

movements as (
    select
        'receipt' as movement_type,
        received_at as moved_at,
        store_id,
        ingredient_id,
        cast(null as bigint) as product_id,
        cast(null as bigint) as order_id,
        cast(null as integer) as line_no,
        goods_receipt_id,
        cast(null as bigint) as waste_id,
        quantity,
        cast(unit_cost as decimal(18, 4)) as unit_cost
    from receipts
    union all
    select
        'sale', u.ordered_at, u.store_id, u.ingredient_id, u.product_id, u.order_id, u.line_no,
        null, null, u.quantity, coalesce(a.average, 0)
    from used as u
    asof left join average_cost as a
        on a.store_id = u.store_id
        and a.ingredient_id = u.ingredient_id
        and u.ordered_at >= a.received_at
    union all
    select
        'waste', w.wasted_at, w.store_id, w.ingredient_id, null, null, null,
        null, w.waste_id, w.quantity, coalesce(a.average, 0)
    from waste as w
    asof left join average_cost as a
        on a.store_id = w.store_id
        and a.ingredient_id = w.ingredient_id
        and w.wasted_at >= a.received_at
)

select
    m.movement_type,
    cast(strftime(m.moved_at, '%Y%m%d') as integer) as date_key,
    m.moved_at,
    s.store_key,
    i.ingredient_key,
    coalesce(p.product_key, -1) as product_key,
    m.store_id,
    m.ingredient_id,
    m.product_id,
    m.order_id,
    m.line_no,
    m.goods_receipt_id,
    m.waste_id,
    m.quantity,
    m.unit_cost,
    m.quantity * m.unit_cost as cost_amount
from movements as m
asof left join {{ ref('dim_store') }} as s
    on s.store_id = m.store_id and m.moved_at >= s.valid_from
asof left join {{ ref('dim_product') }} as p
    on p.product_id = m.product_id and m.moved_at >= p.valid_from
inner join {{ ref('dim_ingredient') }} as i on i.ingredient_id = m.ingredient_id
