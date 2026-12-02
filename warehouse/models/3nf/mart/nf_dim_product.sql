-- Products, type 2: one row per list price record, with the product and its category.
{{ config(alias='dim_product') }}

with history as (
    select
        *,
        row_number() over (partition by product_key order by eff_from) as version_number
    from {{ ref('product_price_history') }}
)

select
    p.product_id * 1000 + h.version_number as product_key,
    p.product_id,
    p.sku,
    p.product_name,
    c.category_id,
    c.category_name,
    coalesce(p.size, 'n/a') as size,
    h.list_price,
    p.is_active,
    case when h.version_number = 1 then timestamp '1900-01-01 00:00:00' else h.eff_from end
        as valid_from,
    h.eff_to as valid_to,
    h.is_current,
    h.version_number
from history as h
inner join {{ ref('product') }} as p on p.product_key = h.product_key
inner join {{ ref('product_category') }} as c on c.category_key = p.category_key
