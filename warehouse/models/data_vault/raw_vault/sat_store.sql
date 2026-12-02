-- Satellite: store descriptive attributes and lifecycle.
{{ dv_sat('store_hk', ['store_id'], ['store_code', 'store_name', 'address_line', 'opened_on', 'closed_on', 'status'], 'stg_store__versions') }}
