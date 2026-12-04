-- Hub: every app device id.
{{ dv_hub('app_device_hk', ['device_id'], [{'model': 'stg_app_event__versions', 'columns': ['device_id']}]) }}
