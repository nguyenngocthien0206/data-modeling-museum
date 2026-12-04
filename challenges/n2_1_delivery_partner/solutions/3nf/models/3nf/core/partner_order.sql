-- Orders placed through the delivery partner, every landed version (a cancellation is a new
-- version). Customer, store and channel are integrated keys.
{{ config(materialized='incremental', unique_key='order_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_partner_order__versions'], 'partner_order_id') }}
),

versions as (
    select *
    from {{ ref('stg_partner_order__versions') }}
    where partner_order_id in (select partner_order_id from changed)
),

kept as (
    {{ edw_versions('versions', ['partner_order_id']) }}
)

select
    {{ edw_key('partner_order', 'k.partner_order_id') }} as order_key,
    k.partner_order_id,
    k.partner_customer_id,
    x.customer_key,
    {{ edw_key('store', 'k.store_id') }} as store_key,
    {{ edw_key('channel', "'delivery'") }} as channel_key,
    k.ordered_at,
    k.status,
    k.created_at,
    k.updated_at,
    k._load_date as load_date,
    k.is_current,
    k.superseded_at
from kept as k
inner join {{ ref('customer_source_xref') }} as x
    on x.source_system = 'delivery_partner' and x.source_customer_id = k.partner_customer_id
