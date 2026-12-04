-- Link: a checkout that became an order, event_id as dependent child.
{{ dv_link('app_event_order_hk', [{'key': 'app_session_hk', 'columns': ['session_id']}, {'key': 'order_hk', 'columns': ['order_id']}], 'stg_app_event__versions', dependent_child=['event_id']) }}
