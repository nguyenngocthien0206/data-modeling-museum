-- App events at the finest grain (the clickstream event fact): one row per tap. The event
-- type and the session id are degenerate dimensions; store, product and the logged-in
-- member point to the dimension versions in effect at the event time. A late-synced event
-- lands on a later day and is simply inserted then.
{{ config(materialized='incremental', unique_key='event_id', incremental_strategy='delete+insert') }}

with changed as (
    {{ kimball_changed_keys(['stg_app_event__versions'], 'event_id') }}
),

events as (
    select *
    from {{ ref('stg_app_event') }}
    where event_id in (select event_id from changed)
)

select
    e.event_id,
    cast(strftime(e.event_at, '%Y%m%d') as integer) as date_key,
    e.event_at,
    e.session_id,
    e.event_type,
    s.store_key,
    coalesce(c.customer_key, -1) as customer_key,
    coalesce(p.product_key, -1) as product_key,
    {{ kimball_surrogate_key('e.device_id', 0) }} as device_key,
    e.store_id,
    coalesce(e.customer_id, -1) as customer_id,
    e.product_id,
    e.device_id,
    e.quantity,
    e.order_id,
    e._load_date
from events as e
asof left join {{ ref('dim_store') }} as s
    on s.store_id = e.store_id and e.event_at >= s.valid_from
asof left join {{ ref('dim_customer') }} as c
    on c.customer_id = e.customer_id and e.event_at >= c.valid_from
asof left join {{ ref('dim_product') }} as p
    on p.product_id = e.product_id and e.event_at >= p.valid_from
