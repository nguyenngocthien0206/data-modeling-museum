-- Hub: every app session id.
{{ dv_hub('app_session_hk', ['session_id'], [{'model': 'stg_app_event__versions', 'columns': ['session_id']}]) }}
