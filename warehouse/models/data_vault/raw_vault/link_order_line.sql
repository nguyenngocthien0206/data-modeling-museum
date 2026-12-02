-- Link: an order line, product in an order, with line_no as dependent child.
{{ dv_link('order_line_hk', [{'key': 'order_hk', 'columns': ['order_id']}, {'key': 'product_hk', 'columns': ['product_id']}], 'stg_order_line__versions', dependent_child=['line_no']) }}
