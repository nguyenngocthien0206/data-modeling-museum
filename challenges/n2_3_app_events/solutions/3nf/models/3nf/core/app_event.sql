-- App event: one tap in a session, with the product and, on a checkout, the order.
{{ config(materialized='incremental', unique_key='event_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_app_event__versions'], 'event_id') }}
)

select
    {{ edw_key('app_event', 'event_id') }} as event_key,
    event_id,
    {{ edw_key('app_session', 'session_id') }} as session_key,
    event_type,
    {{ edw_key('product', 'product_id') }} as product_key,
    quantity,
    {{ edw_key('sales_order', 'order_id') }} as order_key,
    event_at,
    received_at,
    _load_date as load_date
from {{ ref('stg_app_event') }}
where event_id in (select event_id from changed)
