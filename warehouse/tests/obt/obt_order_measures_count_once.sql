-- Order-level measures cannot be double counted on obt_sales: per order, the allocated line
-- discounts and the promotions unnested on the first line both equal the order discount,
-- and gross adds up to the order's line amounts.
with per_order as (
    select
        order_id,
        sum(discount_amount) as allocated,
        sum(gross_amount) as gross,
        count(*) filter (where is_order_first_line) as first_lines
    from {{ ref('obt_sales') }}
    group by order_id
),

unnested as (
    select order_id, sum(p.discount_amount) as listed
    from (
        select order_id, unnest(order_promotions) as p
        from {{ ref('obt_sales') }}
        where is_order_first_line
    )
    group by order_id
),

source as (
    select l.order_id, sum(l.line_amount) as gross, max(coalesce(p.order_discount, 0)) as discount
    from {{ ref('int_order_lines') }} as l
    left join {{ ref('int_order_promotions') }} as p on p.order_id = l.order_id
    group by l.order_id
)

select o.order_id
from per_order as o
inner join source as s on s.order_id = o.order_id
left join unnested as u on u.order_id = o.order_id
where o.first_lines <> 1
    or o.allocated <> s.discount
    or coalesce(u.listed, 0) <> s.discount
    or o.gross <> s.gross
