-- Recipe bridge between product and ingredient, time variant: how much of each ingredient
-- one unit of a product uses, from the recipe's effective date until the product's next
-- recipe. It hangs off the product's durable key, because a recipe does not change when
-- the product's price does (a new dim_product row).
with recipe as (
    select * from {{ ref('stg_recipe') }}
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
    i.ingredient_key,
    r.ingredient_id,
    r.quantity,
    g.valid_from,
    g.valid_to
from recipe as r
inner join ranges as g on g.product_id = r.product_id and g.valid_from = r.effective_from
inner join {{ ref('dim_ingredient') }} as i on i.ingredient_id = r.ingredient_id
