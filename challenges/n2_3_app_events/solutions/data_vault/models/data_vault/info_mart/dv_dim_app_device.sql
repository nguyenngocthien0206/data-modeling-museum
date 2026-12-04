-- App devices, type 1, with the stitched owner from the business vault.
{{ config(alias='dim_app_device') }}

select
    h.device_id * 1000 as device_key,
    h.device_id,
    coalesce(hc.customer_id, -1) as owner_customer_id,
    min(b.started_at) as first_seen_at
from {{ ref('hub_app_device') }} as h
inner join {{ ref('bridge_app_session') }} as b on b.app_device_hk = h.app_device_hk
left join {{ ref('bv_device_owner') }} as o on o.app_device_hk = h.app_device_hk
left join {{ ref('hub_customer') }} as hc on hc.customer_hk = o.customer_hk
group by h.device_id, hc.customer_id
