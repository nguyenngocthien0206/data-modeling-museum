-- Ingredients, type 1: the hub with the newest row of its satellite.
{{ config(alias='dim_ingredient') }}

select
    h.ingredient_id * 1000 as ingredient_key,
    h.ingredient_id,
    s.ingredient_name,
    s.unit
from {{ ref('hub_ingredient') }} as h
inner join {{ ref('sat_ingredient') }} as s on s.ingredient_hk = h.ingredient_hk
qualify row_number() over (partition by h.ingredient_hk order by s.load_date desc) = 1
