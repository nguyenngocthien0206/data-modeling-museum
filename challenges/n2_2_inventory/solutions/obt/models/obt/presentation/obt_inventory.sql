-- One wide table for the stock process (ADR-0004), at stock event grain: a goods receipt, the
-- use of one ingredient by one order line, a waste record or a stock count. Store,
-- ingredient and product attributes sit on the row, and every movement is valued: a receipt
-- at its purchase cost, a use or a waste at the store's moving average cost at that moment.
-- The average moves with every earlier event, so the table is rebuilt in full.
select
    e.event_type,
    e.event_at,
    cast(e.event_at as date) as event_date,
    cast(date_trunc('month', e.event_at) as date) as event_month_start,

    e.store_id,
    s.store_code,
    s.store_name,
    s.province_code as store_province_code,
    s.province_name as store_province_name,

    e.ingredient_id,
    e.ingredient_name,
    e.unit,

    e.goods_receipt_id,
    e.order_id,
    e.line_no,
    e.product_id,
    p.sku,
    p.product_name,
    p.category_name,
    e.waste_id,
    e.waste_reason,

    e.quantity,
    e.counted_quantity,
    case
        when e.event_type = 'receipt' then cast(e.purchase_unit_cost as decimal(18, 4))
        when e.event_type in ('sale', 'waste') then coalesce(c.average_cost, 0)
    end as unit_cost,
    e.quantity * case
        when e.event_type = 'receipt' then cast(e.purchase_unit_cost as decimal(18, 4))
        else coalesce(c.average_cost, 0)
    end as cost_amount,
    e.load_date
from {{ ref('int_stock_events') }} as e
left join {{ ref('int_ingredient_costs') }} as c
    on c.store_id = e.store_id
    and c.ingredient_id = e.ingredient_id
    and e.event_at >= c.valid_from
    and e.event_at < c.valid_to
left join {{ ref('int_store_versions') }} as s on s.store_id = e.store_id and s.is_current
left join {{ ref('int_product_versions') }} as p on p.product_id = e.product_id and p.is_current
