-- Recipe: how much of an ingredient one unit of a product uses, from an effective date. A
-- product's recipe on a day is the set of its rows with the latest effective_from up to
-- that day; a new recipe is a new set of rows, the old ones stay.
select
    {{ edw_key('product', 'product_id') }} as product_key,
    {{ edw_key('ingredient', 'ingredient_id') }} as ingredient_key,
    effective_from,
    quantity,
    _load_date as load_date
from {{ ref('stg_recipe') }}
