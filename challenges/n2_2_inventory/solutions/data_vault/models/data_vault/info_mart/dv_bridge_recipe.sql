-- Recipe bridge between product and ingredient, from the recipe link and its satellite:
-- quantities per unit, valid from a recipe's effective date until the product's next one.
{{ config(alias='bridge_recipe') }}

with recipe as (
    select hp.product_id, hi.ingredient_id, l.effective_from, s.quantity
    from {{ ref('link_recipe') }} as l
    inner join {{ ref('sat_recipe') }} as s on s.recipe_hk = l.recipe_hk
    inner join {{ ref('hub_product') }} as hp on hp.product_hk = l.product_hk
    inner join {{ ref('hub_ingredient') }} as hi on hi.ingredient_hk = l.ingredient_hk
    qualify row_number() over (partition by s.recipe_hk order by s.load_date desc) = 1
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
