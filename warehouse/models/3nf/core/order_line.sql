-- Order lines, every landed version (quantity and price corrections are new versions).
{{ config(materialized='incremental', unique_key='order_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_order_line__versions'], 'order_id') }}
),

versions as (
    select *
    from {{ ref('stg_order_line__versions') }}
    where order_id in (select order_id from changed)
),

kept as (
    {{ edw_versions('versions', ['order_id', 'line_no']) }}
)

select
    {{ edw_key('sales_order', 'order_id') }} as order_key,
    line_no,
    {{ edw_key('product', 'product_id') }} as product_key,
    quantity,
    unit_price,
    line_amount,
    created_at,
    updated_at,
    _load_date as load_date,
    is_current,
    superseded_at
from kept
