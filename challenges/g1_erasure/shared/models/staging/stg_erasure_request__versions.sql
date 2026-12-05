-- Every landed version of `erasure_request`, typed. One row per key per extract.
select
    cast(customer_id as bigint) as customer_id,
    cast(requested_at as timestamp) as requested_at,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at,
    cast(_load_date as date) as _load_date
from {{ landed('erasure_request') }}
