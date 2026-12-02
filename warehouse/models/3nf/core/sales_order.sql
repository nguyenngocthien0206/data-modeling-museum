-- Sales orders, every landed version: a correction or a void is a new version, never an
-- overwrite. The newest version of each order is flagged current. Guest orders have no
-- customer_key.
{{ config(materialized='incremental', unique_key='order_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_sales_order__versions'], 'order_id') }}
),

versions as (
    select *
    from {{ ref('stg_sales_order__versions') }}
    where order_id in (select order_id from changed)
),

kept as (
    {{ edw_versions('versions', ['order_id']) }}
)

select
    {{ edw_key('sales_order', 'order_id') }} as order_key,
    order_id,
    {{ edw_key('store', 'store_id') }} as store_key,
    {{ edw_key('customer', 'customer_id') }} as customer_key,
    {{ edw_key('employee', 'cashier_employee_id') }} as cashier_employee_key,
    {{ edw_key('channel', 'channel_code') }} as channel_key,
    ordered_at,
    status,
    created_at,
    updated_at,
    _load_date as load_date,
    is_current,
    superseded_at
from kept
