-- App events at tap grain, from the event link and satellite, with the session's store,
-- member and device from the session bridge. Same shape as the Kimball star's event fact.
{{ config(
    alias='fct_app_event',
    materialized='incremental',
    unique_key='event_id',
    incremental_strategy='delete+insert'
) }}

with events as (
    select
        l.event_id,
        s.event_at,
        hs.session_id,
        s.event_type,
        st.store_id,
        hc.customer_id,
        hp.product_id,
        hd.device_id,
        s.quantity,
        ho.order_id,
        l.load_date
    from {{ ref('link_app_event') }} as l
    inner join {{ ref('sat_app_event') }} as s on s.app_event_hk = l.app_event_hk
    inner join {{ ref('hub_app_session') }} as hs on hs.app_session_hk = l.app_session_hk
    inner join {{ ref('bridge_app_session') }} as b on b.app_session_hk = l.app_session_hk
    inner join {{ ref('hub_store') }} as st on st.store_hk = b.store_hk
    inner join {{ ref('hub_app_device') }} as hd on hd.app_device_hk = b.app_device_hk
    left join {{ ref('hub_customer') }} as hc on hc.customer_hk = b.customer_hk
    left join {{ ref('link_app_event_product') }} as lp
        on lp.app_session_hk = l.app_session_hk and lp.event_id = l.event_id
    left join {{ ref('hub_product') }} as hp on hp.product_hk = lp.product_hk
    left join {{ ref('link_app_event_order') }} as lo
        on lo.app_session_hk = l.app_session_hk and lo.event_id = l.event_id
    left join {{ ref('hub_order') }} as ho on ho.order_hk = lo.order_hk
    {%- if is_incremental() %}
    where l.load_date > (select coalesce(max(_load_date), date '1900-01-01') from {{ this }})
    {%- endif %}
)

select
    e.event_id,
    cast(strftime(e.event_at, '%Y%m%d') as integer) as date_key,
    e.event_at,
    e.session_id,
    e.event_type,
    ds.store_key,
    coalesce(dc.customer_key, -1) as customer_key,
    coalesce(dp.product_key, -1) as product_key,
    e.device_id * 1000 as device_key,
    e.store_id,
    coalesce(e.customer_id, -1) as customer_id,
    e.product_id,
    e.device_id,
    e.quantity,
    e.order_id,
    e.load_date as _load_date
from events as e
asof left join {{ ref('dv_dim_store') }} as ds
    on ds.store_id = e.store_id and e.event_at >= ds.valid_from
asof left join {{ ref('dv_dim_customer') }} as dc
    on dc.customer_id = e.customer_id and e.event_at >= dc.valid_from
asof left join {{ ref('dv_dim_product') }} as dp
    on dp.product_id = e.product_id and e.event_at >= dp.valid_from
