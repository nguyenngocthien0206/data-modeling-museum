-- Waste: stock thrown away, with the reason.
select
    {{ edw_key('waste', 'waste_id') }} as waste_key,
    waste_id,
    {{ edw_key('store', 'store_id') }} as store_key,
    {{ edw_key('ingredient', 'ingredient_id') }} as ingredient_key,
    wasted_at,
    quantity,
    reason,
    _load_date as load_date
from {{ ref('stg_waste') }}
