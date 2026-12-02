-- Member: personal attributes. Tier and address change over time and live in their own
-- history tables, so this table never holds a value that was true only for a while.
select
    {{ edw_key('customer', 'customer_id') }} as customer_key,
    customer_id,
    full_name,
    phone,
    email,
    date_of_birth,
    gender,
    joined_at,
    _load_date as load_date
from {{ ref('stg_customer') }}
