-- Stock counts: the counted quantity of an ingredient in a store at a moment.
select
    {{ edw_key('store', 'store_id') }} as store_key,
    {{ edw_key('ingredient', 'ingredient_id') }} as ingredient_key,
    counted_at,
    counted_quantity,
    _load_date as load_date
from {{ ref('stg_stock_count') }}
