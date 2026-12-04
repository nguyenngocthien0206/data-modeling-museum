-- Goods receipts, every landed version (a supplier's unit cost correction is a new version).
{{ config(materialized='incremental', unique_key='goods_receipt_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_goods_receipt__versions'], 'goods_receipt_id') }}
),

versions as (
    select *
    from {{ ref('stg_goods_receipt__versions') }}
    where goods_receipt_id in (select goods_receipt_id from changed)
),

kept as (
    {{ edw_versions('versions', ['goods_receipt_id']) }}
)

select
    {{ edw_key('goods_receipt', 'goods_receipt_id') }} as goods_receipt_key,
    goods_receipt_id,
    {{ edw_key('store', 'store_id') }} as store_key,
    {{ edw_key('ingredient', 'ingredient_id') }} as ingredient_key,
    received_at,
    quantity,
    unit_cost,
    created_at,
    updated_at,
    _load_date as load_date,
    is_current,
    superseded_at
from kept
