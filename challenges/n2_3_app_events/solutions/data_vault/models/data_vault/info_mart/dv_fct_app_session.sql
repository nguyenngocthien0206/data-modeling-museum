-- App sessions with their funnel steps, from the session bridge. Same shape as the Kimball
-- star's session fact.
{{ config(
    alias='fct_app_session',
    materialized='incremental',
    unique_key='session_id',
    incremental_strategy='delete+insert'
) }}

with sessions as (
    select
        hs.session_id,
        st.store_id,
        hd.device_id,
        hc.customer_id,
        ho.order_id,
        b.*
    from {{ ref('bridge_app_session') }} as b
    inner join {{ ref('hub_app_session') }} as hs on hs.app_session_hk = b.app_session_hk
    inner join {{ ref('hub_store') }} as st on st.store_hk = b.store_hk
    inner join {{ ref('hub_app_device') }} as hd on hd.app_device_hk = b.app_device_hk
    left join {{ ref('hub_customer') }} as hc on hc.customer_hk = b.customer_hk
    left join {{ ref('hub_order') }} as ho on ho.order_hk = b.order_hk
    {%- if is_incremental() %}
    where b.load_date > (select coalesce(max(_load_date), date '1900-01-01') from {{ this }})
    {%- endif %}
)

select
    x.session_id,
    cast(strftime(x.started_at, '%Y%m%d') as integer) as date_key,
    x.started_at,
    x.ended_at,
    ds.store_key,
    coalesce(dc.customer_key, -1) as customer_key,
    x.device_id * 1000 as device_key,
    x.store_id,
    coalesce(x.customer_id, -1) as customer_id,
    x.device_id,
    x.events,
    x.views,
    x.adds,
    x.removes,
    x.checkouts,
    coalesce(x.order_id, -1) as order_id,
    x.order_checkout_at,
    x.load_date as _load_date
from sessions as x
asof left join {{ ref('dv_dim_store') }} as ds
    on ds.store_id = x.store_id and x.started_at >= ds.valid_from
asof left join {{ ref('dv_dim_customer') }} as dc
    on dc.customer_id = x.customer_id and x.started_at >= dc.valid_from
