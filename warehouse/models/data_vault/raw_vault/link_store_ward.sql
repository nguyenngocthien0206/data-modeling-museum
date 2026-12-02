-- Link: a store located in a ward (driving key: store).
{{ dv_link('store_ward_hk', [{'key': 'store_hk', 'columns': ['store_id']}, {'key': 'ward_hk', 'columns': ['ward_code']}], 'stg_store__versions') }}
