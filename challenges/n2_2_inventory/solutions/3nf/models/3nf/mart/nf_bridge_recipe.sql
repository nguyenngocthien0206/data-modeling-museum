-- Recipe bridge between product and ingredient, from the EDW: quantities per unit, valid
-- from a recipe's effective date until the product's next recipe. Same shape as the
-- Kimball star's bridge, on the product's durable id.
{{ config(alias='bridge_recipe') }}

with recipe as (
    select p.product_id, i.ingredient_id, r.effective_from, r.quantity
    from {{ ref('recipe') }} as r
    inner join {{ ref('product') }} as p on p.product_key = r.product_key
    inner join {{ ref('ingredient') }} as i on i.ingredient_key = r.ingredient_key
),

ranges as (
    select
        product_id,
        effective_from as valid_from,
        coalesce(
            lead(effective_from) over (partition by product_id order by effective_from),
            date '9999-12-31'
        ) as valid_to
    from (select distinct product_id, effective_from from recipe)
)

select
    r.product_id,
    r.ingredient_id * 1000 as ingredient_key,
    r.ingredient_id,
    r.quantity,
    g.valid_from,
    g.valid_to
from recipe as r
inner join ranges as g on g.product_id = r.product_id and g.valid_from = r.effective_from
