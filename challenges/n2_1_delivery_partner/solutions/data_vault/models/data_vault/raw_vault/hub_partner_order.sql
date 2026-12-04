-- Hub: every order id of the delivery partner.
{{ dv_hub('partner_order_hk', ['partner_order_id'], [{'model': 'stg_partner_order__versions', 'columns': ['partner_order_id']}, {'model': 'stg_partner_order_line__versions', 'columns': ['partner_order_id']}]) }}
