-- Per order, the mart's allocated line discounts add up to the order's current discount
-- in the EDW exactly.
with allocated as (
    select order_id, sum(discount_amount) as allocated
    from {{ ref('nf_fct_sales_line') }}
    group by order_id
),

recorded as (
    select o.order_id, sum(op.discount_amount) as recorded
    from {{ ref('order_promotion') }} as op
    inner join {{ ref('sales_order') }} as o on o.order_key = op.order_key and o.is_current
    where op.is_current
    group by o.order_id
)

select a.order_id, a.allocated, coalesce(r.recorded, 0) as recorded
from allocated as a
left join recorded as r on r.order_id = a.order_id
where a.allocated <> coalesce(r.recorded, 0)
