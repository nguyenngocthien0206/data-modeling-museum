-- Satellite: a partner customer's personal data, kept apart so it can be found and erased.
{{ dv_sat('partner_customer_hk', ['partner_customer_id'], ['full_name', 'phone', 'email', 'signed_up_at'], 'stg_partner_customer__versions') }}
