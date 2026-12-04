-- Every landed version of `app_event`, typed and cleaned. One row per key per extract.
-- An event never changes in the source, so `updated_at` is the time the app received it;
-- it gives the stream the same shape as every other versions model.
select
    cast(event_id as bigint) as event_id,
    cast(session_id as bigint) as session_id,
    cast(device_id as bigint) as device_id,
    cast(customer_id as bigint) as customer_id,
    {{ clean_code('event_type') }} as event_type,
    cast(store_id as bigint) as store_id,
    cast(product_id as bigint) as product_id,
    cast(quantity as integer) as quantity,
    cast(order_id as bigint) as order_id,
    cast(event_at as timestamp) as event_at,
    cast(received_at as timestamp) as received_at,
    cast(received_at as timestamp) as updated_at,
    cast(_load_date as date) as _load_date
from {{ landed('app_event') }}
