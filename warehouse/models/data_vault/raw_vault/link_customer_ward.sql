-- Link: a member living in a ward (driving key: customer).
{{ dv_link('customer_ward_hk', [{'key': 'customer_hk', 'columns': ['customer_id']}, {'key': 'ward_hk', 'columns': ['ward_code']}], 'stg_customer__versions') }}
