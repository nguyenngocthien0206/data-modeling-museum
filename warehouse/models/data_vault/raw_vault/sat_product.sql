-- Satellite: product descriptive attributes (rarely change).
{{ dv_sat('product_hk', ['product_id'], ['sku', 'product_name', 'category_id', 'size', 'is_active'], 'stg_product__versions') }}
