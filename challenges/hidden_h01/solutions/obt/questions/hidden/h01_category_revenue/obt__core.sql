-- H01 on the OBT intermediate layer: completed order lines with their order's discount
-- spread over them, the product's category from its current version.
with lines as (
    select
        l.ordered_at,
        l.product_id,
        l.line_amount,
        coalesce(p.order_discount, 0) as order_discount,
        sum(l.line_amount) over (partition by l.order_id) as order_gross
    from int_order_lines as l
    left join int_order_promotions as p on p.order_id = l.order_id
    where l.status = 'completed'
)

select
    v.category_id,
    v.category_name,
    cast(date_trunc('month', l.ordered_at) as date) as month_start,
    sum(l.line_amount)
    - sum(cast(l.order_discount * l.line_amount / l.order_gross as decimal(38, 6)))
        as net_revenue
from lines as l
inner join int_product_versions as v on v.product_id = l.product_id and v.is_current
group by v.category_id, v.category_name, month_start
