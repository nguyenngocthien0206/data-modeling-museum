-- PIT: descriptive attributes and list price of each product, as of every load date on which one of them changed.
{{ dv_pit('hub_product', 'product_hk', [{'model': 'sat_product', 'alias': 'product', 'key': 'product_hk', 'pointer': 'product_hk'}, {'model': 'sat_product_price', 'alias': 'price', 'key': 'product_hk', 'pointer': 'product_hk'}]) }}
