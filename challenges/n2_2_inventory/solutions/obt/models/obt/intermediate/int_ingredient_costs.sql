-- Moving average cost of an ingredient in a store, one row per goods receipt, valid from
-- the receipt until the next one. At a receipt the average becomes (book * average +
-- quantity * unit cost) / (book + quantity), where book is the quantity on the books just
-- before it: the latest count plus the receipts, recipe use and waste since. Each average
-- depends on all earlier ones, so the block is rebuilt in full.
with recursive moves as (
    select
        store_id,
        ingredient_id,
        event_at,
        case when event_type = 'receipt' then quantity else -quantity end as quantity
    from {{ ref('int_stock_events') }}
    where event_type in ('receipt', 'sale', 'waste')
),

running as (
    select
        store_id,
        ingredient_id,
        event_at,
        sum(sum(quantity)) over (
            partition by store_id, ingredient_id order by event_at
        ) as total
    from moves
    group by store_id, ingredient_id, event_at
),

counts as (
    select store_id, ingredient_id, event_at as counted_at, counted_quantity
    from {{ ref('int_stock_events') }}
    where event_type = 'count'
),

receipt_book as (
    select
        r.store_id,
        r.ingredient_id,
        r.event_at as received_at,
        r.quantity,
        r.purchase_unit_cost as unit_cost,
        coalesce(c.counted_quantity, 0) + coalesce(b.total, 0) - coalesce(a.total, 0) as book,
        row_number() over (
            partition by r.store_id, r.ingredient_id order by r.event_at, r.goods_receipt_id
        ) as n
    from {{ ref('int_stock_events') }} as r
    asof left join counts as c
        on c.store_id = r.store_id
        and c.ingredient_id = r.ingredient_id
        and r.event_at > c.counted_at
    asof left join running as b
        on b.store_id = r.store_id
        and b.ingredient_id = r.ingredient_id
        and r.event_at > b.event_at
    asof left join running as a
        on a.store_id = r.store_id
        and a.ingredient_id = r.ingredient_id
        and c.counted_at >= a.event_at
    where r.event_type = 'receipt'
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
)

select
    store_id,
    ingredient_id,
    received_at as valid_from,
    coalesce(
        lead(received_at) over (partition by store_id, ingredient_id order by n),
        timestamp '9999-12-31'
    ) as valid_to,
    average as average_cost
from average_cost
