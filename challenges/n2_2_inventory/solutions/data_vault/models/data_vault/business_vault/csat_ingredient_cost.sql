-- Computed satellite (business vault): the moving average cost of an ingredient in a store,
-- one row per goods receipt, valid from the receipt until the next one. At a receipt the
-- average becomes (book * average + quantity * unit cost) / (book + quantity), where book is
-- the quantity on the books just before it: the latest count plus the receipts, recipe use
-- and waste since. Every average depends on all earlier ones, so it is rebuilt in full.
{{ config(materialized='table') }}

with recursive receipts as (
    select l.goods_receipt_hk, l.store_hk, l.ingredient_hk, s.received_at, s.quantity, s.unit_cost
    from {{ ref('link_goods_receipt') }} as l
    inner join {{ ref('sat_goods_receipt') }} as s on s.goods_receipt_hk = l.goods_receipt_hk
    qualify row_number() over (partition by s.goods_receipt_hk order by s.load_date desc) = 1
),

counts as (
    select l.store_hk, l.ingredient_hk, l.counted_at, s.counted_quantity
    from {{ ref('link_stock_count') }} as l
    inner join {{ ref('sat_stock_count') }} as s on s.stock_count_hk = l.stock_count_hk
    qualify row_number() over (partition by s.stock_count_hk order by s.load_date desc) = 1
),

waste as (
    select l.store_hk, l.ingredient_hk, s.wasted_at, s.quantity
    from {{ ref('link_waste') }} as l
    inner join {{ ref('sat_waste') }} as s on s.waste_hk = l.waste_hk
    qualify row_number() over (partition by s.waste_hk order by s.load_date desc) = 1
),

ledger as (
    select store_hk, ingredient_hk, moved_at, sum(quantity) as quantity
    from (
        select store_hk, ingredient_hk, received_at as moved_at, quantity from receipts
        union all
        select store_hk, ingredient_hk, ordered_at, -quantity from {{ ref('bridge_ingredient_use') }}
        union all
        select store_hk, ingredient_hk, wasted_at, -quantity from waste
    )
    group by store_hk, ingredient_hk, moved_at
),

running as (
    select
        *,
        sum(quantity) over (partition by store_hk, ingredient_hk order by moved_at) as total
    from ledger
),

receipt_book as (
    select
        r.goods_receipt_hk,
        r.store_hk,
        r.ingredient_hk,
        r.received_at,
        r.quantity,
        r.unit_cost,
        coalesce(c.counted_quantity, 0) + coalesce(b.total, 0) - coalesce(a.total, 0) as book,
        row_number() over (
            partition by r.store_hk, r.ingredient_hk order by r.received_at, r.goods_receipt_hk
        ) as n
    from receipts as r
    asof left join counts as c
        on c.store_hk = r.store_hk
        and c.ingredient_hk = r.ingredient_hk
        and r.received_at > c.counted_at
    asof left join running as b
        on b.store_hk = r.store_hk
        and b.ingredient_hk = r.ingredient_hk
        and r.received_at > b.moved_at
    asof left join running as a
        on a.store_hk = r.store_hk
        and a.ingredient_hk = r.ingredient_hk
        and c.counted_at >= a.moved_at
),

average_cost (goods_receipt_hk, store_hk, ingredient_hk, n, received_at, book, average) as (
    select
        goods_receipt_hk,
        store_hk,
        ingredient_hk,
        n,
        received_at,
        book,
        cast(round(cast(quantity * unit_cost as double) / (book + quantity), 4) as decimal(18, 4))
    from receipt_book
    where n = 1
    union all
    select
        x.goods_receipt_hk,
        x.store_hk,
        x.ingredient_hk,
        x.n,
        x.received_at,
        x.book,
        cast(round(
            cast(x.book * a.average + x.quantity * x.unit_cost as double) / (x.book + x.quantity), 4
        ) as decimal(18, 4))
    from average_cost as a
    inner join receipt_book as x
        on x.store_hk = a.store_hk and x.ingredient_hk = a.ingredient_hk and x.n = a.n + 1
)

select
    goods_receipt_hk,
    store_hk,
    ingredient_hk,
    received_at as valid_from,
    coalesce(
        lead(received_at) over (partition by store_hk, ingredient_hk order by n),
        timestamp '9999-12-31'
    ) as valid_to,
    book as book_quantity_before,
    average as average_cost
from average_cost
