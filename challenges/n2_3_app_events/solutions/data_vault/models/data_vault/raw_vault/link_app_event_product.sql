-- Link: an app event about a product (views, adds, removes), event_id as dependent child.
{{ dv_link('app_event_product_hk', [{'key': 'app_session_hk', 'columns': ['session_id']}, {'key': 'product_hk', 'columns': ['product_id']}], 'stg_app_event__versions', dependent_child=['event_id']) }}
