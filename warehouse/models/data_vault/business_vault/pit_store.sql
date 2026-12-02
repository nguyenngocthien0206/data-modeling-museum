-- PIT: attributes and the active ward of each store, as of every load date on which one of them changed.
{{ dv_pit('hub_store', 'store_hk', [{'model': 'sat_store', 'alias': 'store', 'key': 'store_hk', 'pointer': 'store_hk'}, {'model': 'eff_sat_store_ward', 'alias': 'ward', 'key': 'store_hk', 'pointer': 'store_ward_hk', 'where': 'is_active'}]) }}
