-- Every stock event of every store, newest version of each: goods receipts, recipe use of
-- completed order lines (through the recipe in effect on the day of the sale), waste and
-- stock counts, with the ingredient's name and unit. load_date is the extract that brought
-- the event's newest version (the order line's for a recipe use).
with ingredients as (
    select ingredient_id, ingredient_name, unit from {{ ref('stg_ingredient') }}
),

recipe as (
    select * from {{ ref('stg_recipe') }}
),

sold as (
    select l.*, max(r.effective_from) as effective_from
    from {{ ref('int_order_lines') }} as l
    inner join recipe as r
        on r.product_id = l.product_id and r.effective_from <= cast(l.ordered_at as date)
    where l.status = 'completed'
    group by all
),

events as (
    select
        'receipt' as event_type,
        received_at as event_at,
        store_id,
        ingredient_id,
        goods_receipt_id,
        cast(null as bigint) as order_id,
        cast(null as integer) as line_no,
        cast(null as bigint) as product_id,
        cast(null as bigint) as waste_id,
        cast(null as varchar) as waste_reason,
        quantity,
        cast(null as integer) as counted_quantity,
        unit_cost as purchase_unit_cost,
        _load_date as load_date
    from {{ ref('stg_goods_receipt') }}
    union all
    select
        'sale', s.ordered_at, s.store_id, r.ingredient_id, null, s.order_id, s.line_no,
        s.product_id, null, null, s.quantity * r.quantity, null, null, s.load_date
    from sold as s
    inner join recipe as r on r.product_id = s.product_id and r.effective_from = s.effective_from
    union all
    select
        'waste', wasted_at, store_id, ingredient_id, null, null, null,
        null, waste_id, reason, quantity, null, null, _load_date
    from {{ ref('stg_waste') }}
    union all
    select
        'count', counted_at, store_id, ingredient_id, null, null, null,
        null, null, null, null, counted_quantity, null, _load_date
    from {{ ref('stg_stock_count') }}
)

select e.*, i.ingredient_name, i.unit
from events as e
inner join ingredients as i on i.ingredient_id = e.ingredient_id
