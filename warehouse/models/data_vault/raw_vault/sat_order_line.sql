-- Satellite on the order line link: quantities and prices, corrections as new rows.
{{ dv_sat('order_line_hk', ['order_id', 'product_id', 'line_no'], ['quantity', 'unit_price', 'line_amount'], 'stg_order_line__versions') }}
