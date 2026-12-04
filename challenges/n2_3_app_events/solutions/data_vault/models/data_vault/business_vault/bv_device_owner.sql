-- Computed link (business vault): the member who owns an app device, the member of the
-- device's earliest logged-in event. Tying anonymous activity to a member is a business
-- rule, so it lives here, not in the raw vault; rebuilt on every run, since an owner can
-- appear on any day.
{{ config(materialized='table') }}

with events as (
    select l.app_session_hk, l.event_id, s.event_at
    from {{ ref('link_app_event') }} as l
    inner join {{ ref('sat_app_event') }} as s on s.app_event_hk = l.app_event_hk
)

select sl.app_device_hk, sc.customer_hk, e.event_at as first_login_at
from {{ ref('link_app_session_customer') }} as sc
inner join {{ ref('link_app_session') }} as sl on sl.app_session_hk = sc.app_session_hk
inner join events as e on e.app_session_hk = sc.app_session_hk
qualify row_number() over (partition by sl.app_device_hk order by e.event_at, e.event_id) = 1
