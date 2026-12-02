-- Effectivity satellite: which ward a store is linked to, and since when.
{{ dv_eff_sat('store_ward_hk', {'key': 'store_hk', 'columns': ['store_id']}, {'key': 'ward_hk', 'columns': ['ward_code']}, 'stg_store__versions') }}
