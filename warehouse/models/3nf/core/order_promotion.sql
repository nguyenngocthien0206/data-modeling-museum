-- Promotions applied to an order, every landed version (discount corrections are new versions).
{{ config(materialized='incremental', unique_key='order_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_order_promotion__versions'], 'order_id') }}
),

versions as (
    select *
    from {{ ref('stg_order_promotion__versions') }}
    where order_id in (select order_id from changed)
),

kept as (
    {{ edw_versions('versions', ['order_id', 'promotion_id']) }}
)

select
    {{ edw_key('sales_order', 'order_id') }} as order_key,
    {{ edw_key('promotion', 'promotion_id') }} as promotion_key,
    discount_amount,
    created_at,
    updated_at,
    _load_date as load_date,
    is_current,
    superseded_at
from kept
