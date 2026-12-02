-- Satellite: a member's personal data, kept apart so it can be found and erased.
{{ dv_sat('customer_hk', ['customer_id'], ['full_name', 'phone', 'email', 'date_of_birth', 'gender', 'address_line'], 'stg_customer__versions') }}
