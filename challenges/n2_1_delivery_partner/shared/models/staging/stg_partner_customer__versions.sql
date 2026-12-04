-- Every landed version of `partner_customer`, typed and cleaned. One row per key per extract.
select
    {{ clean_code('partner_customer_id') }} as partner_customer_id,
    {{ clean_text('full_name') }} as full_name,
    {{ clean_phone('phone') }} as phone,
    lower({{ clean_text('email') }}) as email,
    cast(signed_up_at as timestamp) as signed_up_at,
    cast(created_at as timestamp) as created_at,
    cast(updated_at as timestamp) as updated_at,
    cast(_load_date as date) as _load_date
from {{ landed('partner_customer') }}
