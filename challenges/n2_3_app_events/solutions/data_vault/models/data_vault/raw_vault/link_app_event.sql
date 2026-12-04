-- Link: an app event in a session, with event_id as dependent child (a non-historized
-- link: events never change).
{{ dv_link('app_event_hk', [{'key': 'app_session_hk', 'columns': ['session_id']}], 'stg_app_event__versions', dependent_child=['event_id']) }}
