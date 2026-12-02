-- Per order, the discounts allocated to lines must add up to the order's discount exactly.
with allocated as (
    select order_id, sum(discount_amount) as allocated
    from {{ ref('fct_sales_line') }}
    group by order_id
),

recorded as (
    select order_id, sum(discount_amount) as recorded
    from {{ ref('stg_order_promotion') }}
    group by order_id
)

select a.order_id, a.allocated, coalesce(r.recorded, 0) as recorded
from allocated as a
left join recorded as r on r.order_id = a.order_id
where a.allocated <> coalesce(r.recorded, 0)
