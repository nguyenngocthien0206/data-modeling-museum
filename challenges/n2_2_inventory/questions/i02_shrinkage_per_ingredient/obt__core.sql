-- i02 on the OBT intermediate layer: the last count and every movement before it, all from
-- the stock events building block (one self-join).
with last_count as (
    select store_id, ingredient_id, event_at as counted_at, counted_quantity
    from int_stock_events
    where event_type = 'count'
    qualify row_number() over (partition by store_id, ingredient_id order by event_at desc) = 1
),

totals as (
    select
        l.store_id,
        l.ingredient_id,
        l.counted_quantity as last_counted,
        sum(case when e.event_type = 'receipt' then e.quantity else 0 end) as received,
        sum(case when e.event_type = 'sale' then e.quantity else 0 end) as used,
        sum(case when e.event_type = 'waste' then e.quantity else 0 end) as wasted
    from last_count as l
    inner join int_stock_events as e
        on e.store_id = l.store_id
        and e.ingredient_id = l.ingredient_id
        and e.event_at < l.counted_at
        and e.event_type <> 'count'
    group by l.store_id, l.ingredient_id, l.counted_quantity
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
