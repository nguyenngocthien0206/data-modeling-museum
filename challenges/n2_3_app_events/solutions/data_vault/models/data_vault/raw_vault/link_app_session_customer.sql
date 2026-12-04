-- Link: a logged-in app session belongs to a member (anonymous sessions have no row).
{{ dv_link('app_session_customer_hk', [{'key': 'app_session_hk', 'columns': ['session_id']}, {'key': 'customer_hk', 'columns': ['customer_id']}], 'stg_app_event__versions') }}
