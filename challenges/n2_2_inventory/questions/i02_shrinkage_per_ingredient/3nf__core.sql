-- i02 on the 3NF core: receipts, recipe use, waste and counts are all atomic EDW records;
-- everything before each store's last count of the ingredient is summed.
with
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

last_count as (
    select store_id, ingredient_id, counted_at, counted_quantity
    from counts
    qualify row_number() over (partition by store_id, ingredient_id order by counted_at desc) = 1
),

moved as (
    select store_id, ingredient_id, received_at as moved_at, quantity, 'receipt' as kind
    from receipts
    union all
    select store_id, ingredient_id, ordered_at, quantity, 'use' from used
    union all
    select store_id, ingredient_id, wasted_at, quantity, 'waste' from wasted
),

totals as (
    select
        l.store_id,
        l.ingredient_id,
        l.counted_quantity as last_counted,
        sum(case when m.kind = 'receipt' then m.quantity else 0 end) as received,
        sum(case when m.kind = 'use' then m.quantity else 0 end) as used,
        sum(case when m.kind = 'waste' then m.quantity else 0 end) as wasted
    from last_count as l
    inner join moved as m
        on m.store_id = l.store_id
        and m.ingredient_id = l.ingredient_id
        and m.moved_at < l.counted_at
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
