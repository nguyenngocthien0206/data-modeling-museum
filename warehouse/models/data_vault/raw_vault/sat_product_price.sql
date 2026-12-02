-- Satellite: product list price, split off because it changes more often.
{{ dv_sat('product_hk', ['product_id'], ['list_price'], 'stg_product__versions') }}
