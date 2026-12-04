-- App sessions (the clickstream session fact): one row per session with its funnel steps
-- counted, the checkout's order id and when it was placed. A late-synced event rewrites its
-- session.
{{ config(materialized='incremental', unique_key='session_id', incremental_strategy='delete+insert') }}

with changed as (
    {{ kimball_changed_keys(['stg_app_event__versions'], 'session_id') }}
),

sessions as (
    select
        session_id,
        any_value(store_id) as store_id,
        any_value(device_id) as device_id,
        max(customer_id) as customer_id,
        min(event_at) as started_at,
        max(event_at) as ended_at,
        count(*) as events,
        count(*) filter (where event_type = 'view_menu') as views,
        count(*) filter (where event_type = 'add_to_cart') as adds,
        count(*) filter (where event_type = 'remove_from_cart') as removes,
        count(*) filter (where event_type = 'checkout') as checkouts,
        max(order_id) as order_id,
        min(event_at) filter (where order_id is not null) as order_checkout_at,
        max(_load_date) as _load_date
    from {{ ref('stg_app_event') }}
    where session_id in (select session_id from changed)
    group by session_id
)

select
    x.session_id,
    cast(strftime(x.started_at, '%Y%m%d') as integer) as date_key,
    x.started_at,
    x.ended_at,
    s.store_key,
    coalesce(c.customer_key, -1) as customer_key,
    {{ kimball_surrogate_key('x.device_id', 0) }} as device_key,
    x.store_id,
    coalesce(x.customer_id, -1) as customer_id,
    x.device_id,
    x.events,
    x.views,
    x.adds,
    x.removes,
    x.checkouts,
    coalesce(x.order_id, -1) as order_id,
    x.order_checkout_at,
    x._load_date
from sessions as x
asof left join {{ ref('dim_store') }} as s
    on s.store_id = x.store_id and x.started_at >= s.valid_from
asof left join {{ ref('dim_customer') }} as c
    on c.customer_id = x.customer_id and x.started_at >= c.valid_from
