-- App sessions with their funnel steps counted, from the EDW. Same shape as the Kimball
-- star's session fact; a late-synced event rewrites its session.
{{ config(
    alias='fct_app_session',
    materialized='incremental',
    unique_key='session_id',
    incremental_strategy='delete+insert'
) }}

with changed as (
    select session_key from {{ ref('app_session') }}
    {%- if is_incremental() %}
    where load_date > (select coalesce(max(_load_date), date '1900-01-01') from {{ this }})
    {%- endif %}
),

sessions as (
    select
        x.session_id,
        any_value(s.store_id) as store_id,
        any_value(d.device_id) as device_id,
        any_value(c.customer_id) as customer_id,
        any_value(x.started_at) as started_at,
        max(e.event_at) as ended_at,
        count(*) as events,
        count(*) filter (where e.event_type = 'view_menu') as views,
        count(*) filter (where e.event_type = 'add_to_cart') as adds,
        count(*) filter (where e.event_type = 'remove_from_cart') as removes,
        count(*) filter (where e.event_type = 'checkout') as checkouts,
        max(o.order_id) as order_id,
        min(e.event_at) filter (where o.order_id is not null) as order_checkout_at,
        any_value(x.load_date) as _load_date
    from {{ ref('app_session') }} as x
    inner join {{ ref('app_event') }} as e on e.session_key = x.session_key
    inner join {{ ref('store') }} as s on s.store_key = x.store_key
    inner join {{ ref('app_device') }} as d on d.device_key = x.device_key
    left join {{ ref('customer') }} as c on c.customer_key = x.customer_key
    left join (
        select distinct order_key, order_id from {{ ref('sales_order') }}
    ) as o on o.order_key = e.order_key
    where x.session_key in (select session_key from changed)
    group by x.session_id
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
    x._load_date
from sessions as x
asof left join {{ ref('nf_dim_store') }} as ds
    on ds.store_id = x.store_id and x.started_at >= ds.valid_from
asof left join {{ ref('nf_dim_customer') }} as dc
    on dc.customer_id = x.customer_id and x.started_at >= dc.valid_from
