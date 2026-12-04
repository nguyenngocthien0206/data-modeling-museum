-- Products, type 2 on every attribute: each list price change opens a new row, so a sale
-- joins to the price that was on the menu board at the time.
{{ config(materialized='incremental', unique_key='product_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ kimball_changed_keys(['stg_product__versions'], 'product_id') }}
),

versions as (
    select *
    from {{ ref('stg_product__versions') }}
    where product_id in (select product_id from changed)
),

history as (
    {{ kimball_scd2('versions', 'product_id', [
        'sku', 'product_name', 'category_id', 'size', 'list_price', 'is_active'
    ]) }}
)

select
    {{ kimball_surrogate_key('h.product_id', 'h.version_number') }} as product_key,
    h.product_id,
    h.sku,
    h.product_name,
    h.category_id,
    c.category_name,
    coalesce(h.size, 'n/a') as size,
    h.list_price,
    case
        when h.list_price < 40000 then 'low'
        when h.list_price < 60000 then 'mid'
        else 'high'
    end as price_band,
    h.is_active,
    h.valid_from,
    h.valid_to,
    h.is_current,
    h.version_number,
    h._load_date
from history as h
left join {{ ref('stg_product_category') }} as c on c.category_id = h.category_id
