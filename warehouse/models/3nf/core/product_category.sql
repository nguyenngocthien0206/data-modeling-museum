-- Product category: reference data.
select
    {{ edw_key('product_category', 'category_id') }} as category_key,
    category_id,
    category_name,
    _load_date as load_date
from {{ ref('stg_product_category') }}
