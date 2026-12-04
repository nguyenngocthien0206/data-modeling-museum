-- Ingredients, type 1, from the EDW.
{{ config(alias='dim_ingredient') }}

select
    ingredient_id * 1000 as ingredient_key,
    ingredient_id,
    ingredient_name,
    unit
from {{ ref('ingredient') }}
