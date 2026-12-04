-- i02 on the Data Vault information mart: the same star shape as Kimball, so this SQL is
-- the same as the Kimball answer. Notes from the Kimball file:
-- i02 on the Kimball star: the last count from the stock count snapshot, and every movement
-- before it from the inventory transaction fact.
with last_count as (
    select store_id, ingredient_id, counted_at, counted_quantity
    from fct_stock_count
    qualify row_number() over (partition by store_id, ingredient_id order by counted_at desc) = 1
),

moved as (
    select
        l.store_id,
        l.ingredient_id,
        l.counted_quantity as last_counted,
        sum(case when t.movement_type = 'receipt' then t.quantity else 0 end) as received,
        sum(case when t.movement_type = 'sale' then t.quantity else 0 end) as used,
        sum(case when t.movement_type = 'waste' then t.quantity else 0 end) as wasted
    from last_count as l
    inner join fct_inventory_transaction as t
        on t.store_id = l.store_id
        and t.ingredient_id = l.ingredient_id
        and t.moved_at < l.counted_at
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
from moved
where received > 0
