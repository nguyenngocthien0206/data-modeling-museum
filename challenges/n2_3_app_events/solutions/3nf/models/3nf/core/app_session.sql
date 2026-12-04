-- App session: the device, the store and the logged-in member are facts about the session,
-- not about each event, so they live here once (third normal form).
{{ config(materialized='incremental', unique_key='session_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_app_event__versions'], 'session_id') }}
)

select
    {{ edw_key('app_session', 'session_id') }} as session_key,
    session_id,
    {{ edw_key('app_device', 'any_value(device_id)') }} as device_key,
    {{ edw_key('store', 'any_value(store_id)') }} as store_key,
    {{ edw_key('customer', 'max(customer_id)') }} as customer_key,
    min(event_at) as started_at,
    max(_load_date) as load_date
from {{ ref('stg_app_event') }}
where session_id in (select session_id from changed)
group by session_id
