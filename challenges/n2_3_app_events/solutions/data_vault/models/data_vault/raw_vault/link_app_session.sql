-- Link: an app session runs on a device, for a store.
{{ dv_link('app_session_link_hk', [{'key': 'app_session_hk', 'columns': ['session_id']}, {'key': 'app_device_hk', 'columns': ['device_id']}, {'key': 'store_hk', 'columns': ['store_id']}], 'stg_app_event__versions') }}
