-- App devices, type 1. The owner is the member of the device's earliest logged-in event, so
-- a member's anonymous sessions on their own device can be attributed to them (identity
-- stitching). An owner found later overwrites "no owner"; facts keep pointing to the device.
with first_login as (
    select device_id, customer_id
    from {{ ref('stg_app_event') }}
    where customer_id is not null
    qualify row_number() over (partition by device_id order by event_at, event_id) = 1
)

select
    {{ kimball_surrogate_key('e.device_id', 0) }} as device_key,
    e.device_id,
    coalesce(f.customer_id, -1) as owner_customer_id,
    min(e.event_at) as first_seen_at
from {{ ref('stg_app_event') }} as e
left join first_login as f on f.device_id = e.device_id
group by e.device_id, f.customer_id
