-- Link: a partner order placed by a partner customer, fulfilled by a store.
{{ dv_link('partner_order_link_hk', [{'key': 'partner_order_hk', 'columns': ['partner_order_id']}, {'key': 'partner_customer_hk', 'columns': ['partner_customer_id']}, {'key': 'store_hk', 'columns': ['store_id']}], 'stg_partner_order__versions') }}
