-- The member who owns each app device: the member of the device's earliest logged-in event.
-- Devices never used logged in have no row. load_date is the extract of that deciding event,
-- so a late event that moves the owner shows up as new. Rebuilt on every run: a device can
-- get its owner on any day.
{{ config(materialized='table') }}

select
    device_id,
    customer_id as owner_customer_id,
    event_at as first_login_at,
    _load_date as load_date
from {{ ref('stg_app_event') }}
where customer_id is not null
qualify row_number() over (partition by device_id order by event_at, event_id) = 1
