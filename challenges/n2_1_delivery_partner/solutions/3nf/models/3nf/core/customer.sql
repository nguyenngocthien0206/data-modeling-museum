-- Customer: personal attributes, integrated across sources. Members come from the POS
-- membership system; partner customers whose normalized phone is not a member's are new
-- customers of the chain. Tier and address change over time and live in their own history
-- tables (members only), so this table never holds a value that was true only for a while.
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

union all by name

select
    {{ edw_key('partner_customer', 'p.partner_customer_id') }} as customer_key,
    p.full_name,
    p.phone,
    p.email,
    p._load_date as load_date
from {{ ref('stg_partner_customer') }} as p
where p.phone not in (select phone from {{ ref('stg_customer') }})
