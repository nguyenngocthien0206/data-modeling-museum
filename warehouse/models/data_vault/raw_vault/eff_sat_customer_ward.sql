-- Effectivity satellite: which ward a member is linked to, and since when.
{{ dv_eff_sat('customer_ward_hk', {'key': 'customer_hk', 'columns': ['customer_id']}, {'key': 'ward_hk', 'columns': ['ward_code']}, 'stg_customer__versions') }}
