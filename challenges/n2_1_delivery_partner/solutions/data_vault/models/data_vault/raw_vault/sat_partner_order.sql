-- Satellite: partner order context; a cancellation is a new row with status cancelled.
{{ dv_sat('partner_order_hk', ['partner_order_id'], ['ordered_at', 'status'], 'stg_partner_order__versions') }}
