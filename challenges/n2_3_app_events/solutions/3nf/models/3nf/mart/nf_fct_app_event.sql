-- App events at tap grain, from the EDW, with the session's store, member and device
-- copied down. Same shape as the Kimball star's event fact.
{{ config(
    alias='fct_app_event',
    materialized='incremental',
    unique_key='event_id',
    incremental_strategy='delete+insert'
) }}

with events as (
    select
        e.event_id,
        e.event_at,
        x.session_id,
        e.event_type,
        s.store_id,
        c.customer_id,
        p.product_id,
        d.device_id,
        e.quantity,
        o.order_id,
        e.load_date
    from {{ ref('app_event') }} as e
    inner join {{ ref('app_session') }} as x on x.session_key = e.session_key
    inner join {{ ref('store') }} as s on s.store_key = x.store_key
    inner join {{ ref('app_device') }} as d on d.device_key = x.device_key
    left join {{ ref('customer') }} as c on c.customer_key = x.customer_key
    left join {{ ref('product') }} as p on p.product_key = e.product_key
    left join (
        select distinct order_key, order_id from {{ ref('sales_order') }}
    ) as o on o.order_key = e.order_key
    {%- if is_incremental() %}
    where e.load_date > (select coalesce(max(_load_date), date '1900-01-01') from {{ this }})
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
asof left join {{ ref('nf_dim_store') }} as ds
    on ds.store_id = e.store_id and e.event_at >= ds.valid_from
asof left join {{ ref('nf_dim_customer') }} as dc
    on dc.customer_id = e.customer_id and e.event_at >= dc.valid_from
asof left join {{ ref('nf_dim_product') }} as dp
    on dp.product_id = e.product_id and e.event_at >= dp.valid_from
