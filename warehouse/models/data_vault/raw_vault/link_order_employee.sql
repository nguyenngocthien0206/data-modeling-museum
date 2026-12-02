-- Link: the cashier of an order.
{{ dv_link('order_employee_hk', [{'key': 'order_hk', 'columns': ['order_id']}, {'key': 'employee_hk', 'columns': ['cashier_employee_id']}], 'stg_sales_order__versions') }}
