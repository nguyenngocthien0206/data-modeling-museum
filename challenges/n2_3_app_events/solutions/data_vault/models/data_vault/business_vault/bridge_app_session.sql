-- Bridge over app sessions (business vault): each session resolved once into its device,
-- store, logged-in member and stitched member (the logged-in one, else the device's owner),
-- with its funnel steps counted and the order its checkout became. Members and orders that
-- are missing get the zero key. Rebuilt on every run: a late event or a new device owner
-- changes old sessions.
{{ config(materialized='table') }}

with events as (
    select l.app_session_hk, l.event_id, s.event_type, s.event_at, l.load_date
    from {{ ref('link_app_event') }} as l
    inner join {{ ref('sat_app_event') }} as s on s.app_event_hk = l.app_event_hk
),

sessions as (
    select
        app_session_hk,
        min(event_at) as started_at,
        max(event_at) as ended_at,
        count(*) as events,
        count(*) filter (where event_type = 'view_menu') as views,
        count(*) filter (where event_type = 'add_to_cart') as adds,
        count(*) filter (where event_type = 'remove_from_cart') as removes,
        count(*) filter (where event_type = 'checkout') as checkouts,
        max(load_date) as load_date
    from events
    group by app_session_hk
),

checkout as (
    select o.app_session_hk, any_value(o.order_hk) as order_hk, min(e.event_at) as order_checkout_at
    from {{ ref('link_app_event_order') }} as o
    inner join events as e on e.app_session_hk = o.app_session_hk and e.event_id = o.event_id
    group by o.app_session_hk
)

select
    x.app_session_hk,
    sl.app_device_hk,
    sl.store_hk,
    coalesce(sc.customer_hk, {{ dv_zero_key() }}) as customer_hk,
    coalesce(sc.customer_hk, d.customer_hk, {{ dv_zero_key() }}) as member_customer_hk,
    coalesce(c.order_hk, {{ dv_zero_key() }}) as order_hk,
    c.order_checkout_at,
    x.started_at,
    x.ended_at,
    x.events,
    x.views,
    x.adds,
    x.removes,
    x.checkouts,
    x.load_date
from sessions as x
inner join {{ ref('link_app_session') }} as sl on sl.app_session_hk = x.app_session_hk
left join {{ ref('link_app_session_customer') }} as sc on sc.app_session_hk = x.app_session_hk
left join {{ ref('bv_device_owner') }} as d on d.app_device_hk = sl.app_device_hk
left join checkout as c on c.app_session_hk = x.app_session_hk
