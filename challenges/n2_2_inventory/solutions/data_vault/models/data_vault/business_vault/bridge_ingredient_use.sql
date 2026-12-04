-- Bridge over recipe use (business vault): every completed order line, through the recipe
-- in effect on the day of the sale, to the quantity of each ingredient it used. Applying a
-- recipe is a business rule, so it lives here, not in the raw vault. Rebuilt on every run,
-- because a late correction of an order or a line changes what it used.
{{ config(materialized='table') }}

with orders as (
    select order_hk, ordered_at, status
    from {{ ref('sat_order') }}
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

lines as (
    select order_line_hk, quantity
    from {{ ref('sat_order_line') }}
    qualify row_number() over (partition by order_line_hk order by load_date desc) = 1
),

recipe as (
    select l.product_hk, l.ingredient_hk, l.effective_from, s.quantity
    from {{ ref('link_recipe') }} as l
    inner join {{ ref('sat_recipe') }} as s on s.recipe_hk = l.recipe_hk
    qualify row_number() over (partition by s.recipe_hk order by s.load_date desc) = 1
),

sold as (
    select b.order_line_hk, b.product_hk, b.store_hk, o.ordered_at, li.quantity
    from {{ ref('bridge_order_line') }} as b
    inner join orders as o on o.order_hk = b.order_hk
    inner join lines as li on li.order_line_hk = b.order_line_hk
    where o.status = 'completed'
),

in_effect as (
    select s.order_line_hk, max(r.effective_from) as effective_from
    from sold as s
    inner join recipe as r
        on r.product_hk = s.product_hk and r.effective_from <= cast(s.ordered_at as date)
    group by s.order_line_hk
)

select
    s.order_line_hk,
    s.product_hk,
    s.store_hk,
    r.ingredient_hk,
    s.ordered_at,
    s.quantity * r.quantity as quantity
from sold as s
inner join in_effect as e on e.order_line_hk = s.order_line_hk
inner join recipe as r on r.product_hk = s.product_hk and r.effective_from = e.effective_from
