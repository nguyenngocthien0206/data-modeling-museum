-- Ingredients kept in stock (type 1: a corrected name or unit overwrites the row).
select
    {{ kimball_surrogate_key('ingredient_id', 0) }} as ingredient_key,
    ingredient_id,
    ingredient_name,
    unit
from {{ ref('stg_ingredient') }}
