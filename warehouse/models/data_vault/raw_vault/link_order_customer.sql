-- Link: the member who placed an order (guest orders have none).
{{ dv_link('order_customer_hk', [{'key': 'order_hk', 'columns': ['order_id']}, {'key': 'customer_hk', 'columns': ['customer_id']}], 'stg_sales_order__versions') }}
