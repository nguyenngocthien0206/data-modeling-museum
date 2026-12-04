-- Ingredient: what the stores keep in stock, and the unit it is counted in.
select
    {{ edw_key('ingredient', 'ingredient_id') }} as ingredient_key,
    ingredient_id,
    ingredient_name,
    unit,
    _load_date as load_date
from {{ ref('stg_ingredient') }}
