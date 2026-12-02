-- Product: what is sold. The list price changes over time and lives in product_price_history.
select
    {{ edw_key('product', 'product_id') }} as product_key,
    product_id,
    sku,
    product_name,
    {{ edw_key('product_category', 'category_id') }} as category_key,
    size,
    is_active,
    _load_date as load_date
from {{ ref('stg_product') }}
