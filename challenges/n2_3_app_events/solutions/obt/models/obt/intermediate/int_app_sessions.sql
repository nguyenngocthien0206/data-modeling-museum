-- App sessions with their funnel steps, the products added to the cart and the order the
-- checkout became. A session is rebuilt when any of its events lands, so a late-synced event
-- rewrites its session only.
{{ config(materialized='incremental', unique_key='session_id', incremental_strategy='delete+insert') }}

with changed as (
    select distinct session_id
    from {{ ref('stg_app_event__versions') }}
    {%- if is_incremental() %}
    where _load_date > (select max(load_date) from {{ this }})
    {%- endif %}
),

events as (
    select *
    from {{ ref('stg_app_event') }}
    where session_id in (select session_id from changed)
)

select
    session_id,
    any_value(device_id) as device_id,
    any_value(store_id) as store_id,
    max(customer_id) as customer_id,
    min(event_at) as started_at,
    max(event_at) as ended_at,
    count(*) as events,
    count(*) filter (where event_type = 'view_menu') as views,
    count(*) filter (where event_type = 'add_to_cart') as adds,
    count(*) filter (where event_type = 'remove_from_cart') as removes,
    count(*) filter (where event_type = 'checkout') as checkouts,
    coalesce(
        list(distinct product_id order by product_id)
            filter (where event_type = 'add_to_cart'),
        []
    ) as added_product_ids,
    max(order_id) as order_id,
    min(event_at) filter (where order_id is not null) as checkout_at,
    max(_load_date) as load_date
from events
group by session_id
