-- Product history: a version per list price change, with the price it replaced.
-- Descriptive attributes (never changed in the base data) come from the newest version.
with history as (
    {{ obt_history(ref('stg_product__versions'), 'product_id', ['list_price']) }}
)

select
    h.product_id,
    latest.sku,
    latest.product_name,
    latest.category_id,
    c.category_name,
    latest.size,
    h.list_price,
    lag(h.list_price) over (partition by h.product_id order by h.valid_from) as previous_list_price,
    h.valid_from,
    h.valid_to,
    h.is_current,
    h.load_date,
    h.key_load_date
from history as h
inner join {{ ref('stg_product') }} as latest on latest.product_id = h.product_id
left join {{ ref('stg_product_category') }} as c on c.category_id = latest.category_id
