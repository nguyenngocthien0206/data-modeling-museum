-- Every landed version of `partner_order`, typed and cleaned. One row per key per extract.
select
    {{ clean_code('partner_order_id') }} as partner_order_id,
    {{ clean_code('partner_customer_id') }} as partner_customer_id,
    cast(store_id as bigint) as store_id,
    cast(ordered_at as timestamp) as ordered_at,
    {{ clean_code('status') }} as status,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at,
    cast(_load_date as date) as _load_date
from {{ landed('partner_order') }}
