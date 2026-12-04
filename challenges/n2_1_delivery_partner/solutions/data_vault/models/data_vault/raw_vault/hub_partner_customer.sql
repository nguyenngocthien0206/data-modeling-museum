-- Hub: every customer id of the delivery partner (its own business key).
{{ dv_hub('partner_customer_hk', ['partner_customer_id'], [{'model': 'stg_partner_customer__versions', 'columns': ['partner_customer_id']}, {'model': 'stg_partner_order__versions', 'columns': ['partner_customer_id']}]) }}
