-- Link: the store an order was placed in.
{{ dv_link('order_store_hk', [{'key': 'order_hk', 'columns': ['order_id']}, {'key': 'store_hk', 'columns': ['store_id']}], 'stg_sales_order__versions') }}
