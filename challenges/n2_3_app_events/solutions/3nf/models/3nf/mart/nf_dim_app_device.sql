-- App devices, type 1, with the stitched owner, from the EDW. Same shape as the Kimball star.
{{ config(alias='dim_app_device') }}

select
    d.device_id * 1000 as device_key,
    d.device_id,
    coalesce(c.customer_id, -1) as owner_customer_id,
    d.first_seen_at
from {{ ref('app_device') }} as d
left join {{ ref('customer') }} as c on c.customer_key = d.owner_customer_key
