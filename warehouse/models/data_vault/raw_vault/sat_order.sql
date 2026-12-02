-- Satellite: order context; a void is a new row with status voided (status tracking).
{{ dv_sat('order_hk', ['order_id'], ['ordered_at', 'status', 'channel_code'], 'stg_sales_order__versions') }}
