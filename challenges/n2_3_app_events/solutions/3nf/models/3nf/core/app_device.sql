-- App device, with the member who owns it: the member of its earliest logged-in event.
-- Ownership is an integration rule (like the customer cross-reference), so it is settled
-- once, here, and a device nobody logged in on has no owner.
with first_login as (
    select device_id, customer_id
    from {{ ref('stg_app_event') }}
    where customer_id is not null
    qualify row_number() over (partition by device_id order by event_at, event_id) = 1
)

select
    {{ edw_key('app_device', 'e.device_id') }} as device_key,
    e.device_id,
    {{ edw_key('customer', 'f.customer_id') }} as owner_customer_key,
    min(e.event_at) as first_seen_at,
    max(e._load_date) as load_date
from {{ ref('stg_app_event') }} as e
left join first_login as f on f.device_id = e.device_id
group by e.device_id, f.customer_id
