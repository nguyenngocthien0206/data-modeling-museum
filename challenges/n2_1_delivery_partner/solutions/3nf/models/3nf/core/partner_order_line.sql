-- Lines of delivery partner orders, every landed version. The partner names products by SKU;
-- the EDW resolves them to its product keys.
{{ config(materialized='incremental', unique_key='order_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_partner_order_line__versions'], 'partner_order_id') }}
),

versions as (
    select *
    from {{ ref('stg_partner_order_line__versions') }}
    where partner_order_id in (select partner_order_id from changed)
),

kept as (
    {{ edw_versions('versions', ['partner_order_id', 'line_no']) }}
)

select
    {{ edw_key('partner_order', 'k.partner_order_id') }} as order_key,
    k.line_no,
    {{ edw_key('product', 'p.product_id') }} as product_key,
    k.quantity,
    k.unit_price,
    k.line_amount,
    k.created_at,
    k.updated_at,
    k._load_date as load_date,
    k.is_current,
    k.superseded_at
from kept as k
inner join {{ ref('stg_product') }} as p on p.sku = k.sku
