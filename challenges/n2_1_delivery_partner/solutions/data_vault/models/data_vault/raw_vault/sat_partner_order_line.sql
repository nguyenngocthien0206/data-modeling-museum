-- Satellite on the partner order line link: the SKU as the partner sends it, quantity, prices.
{{ dv_sat('partner_order_line_hk', ['partner_order_id', 'line_no'], ['sku', 'quantity', 'unit_price', 'line_amount'], 'stg_partner_order_line__versions') }}
