-- i02 on the Data Vault core: receipts, counts and waste from their links and satellites,
-- recipe use from the business vault bridge, everything before the last count.
with receipts as (
    select l.store_hk, l.ingredient_hk, s.received_at as moved_at, s.quantity
    from link_goods_receipt as l
    inner join sat_goods_receipt as s on s.goods_receipt_hk = l.goods_receipt_hk
    qualify row_number() over (partition by s.goods_receipt_hk order by s.load_date desc) = 1
),

waste as (
    select l.store_hk, l.ingredient_hk, s.wasted_at as moved_at, s.quantity
    from link_waste as l
    inner join sat_waste as s on s.waste_hk = l.waste_hk
    qualify row_number() over (partition by s.waste_hk order by s.load_date desc) = 1
),

counts as (
    select l.store_hk, l.ingredient_hk, l.counted_at, s.counted_quantity
    from link_stock_count as l
    inner join sat_stock_count as s on s.stock_count_hk = l.stock_count_hk
    qualify row_number() over (partition by s.stock_count_hk order by s.load_date desc) = 1
),

last_count as (
    select *
    from counts
    qualify row_number() over (partition by store_hk, ingredient_hk order by counted_at desc) = 1
),

moved as (
    select store_hk, ingredient_hk, moved_at, quantity, 'receipt' as kind from receipts
    union all
    select store_hk, ingredient_hk, ordered_at, quantity, 'use' from bridge_ingredient_use
    union all
    select store_hk, ingredient_hk, moved_at, quantity, 'waste' from waste
),

totals as (
    select
        hs.store_id,
        hi.ingredient_id,
        l.counted_quantity as last_counted,
        sum(case when m.kind = 'receipt' then m.quantity else 0 end) as received,
        sum(case when m.kind = 'use' then m.quantity else 0 end) as used,
        sum(case when m.kind = 'waste' then m.quantity else 0 end) as wasted
    from last_count as l
    inner join moved as m
        on m.store_hk = l.store_hk
        and m.ingredient_hk = l.ingredient_hk
        and m.moved_at < l.counted_at
    inner join hub_store as hs on hs.store_hk = l.store_hk
    inner join hub_ingredient as hi on hi.ingredient_hk = l.ingredient_hk
    group by hs.store_id, hi.ingredient_id, l.counted_quantity
)

select
    store_id,
    ingredient_id,
    received,
    used,
    wasted,
    last_counted,
    received - used - wasted - last_counted as shrinkage,
    (received - used - wasted - last_counted) / nullif(used, 0) as shrinkage_rate
from totals
where received > 0
