-- Which customer every source's customer id is. Identity is the normalized phone: a partner
-- customer with a member's phone is that member, so the member system's profile wins.
select
    'pos' as source_system,
    cast(customer_id as varchar) as source_customer_id,
    {{ edw_key('customer', 'customer_id') }} as customer_key,
    _load_date as load_date
from {{ ref('stg_customer') }}

union all

select
    'delivery_partner' as source_system,
    p.partner_customer_id as source_customer_id,
    coalesce(
        {{ edw_key('customer', 'm.customer_id') }},
        {{ edw_key('partner_customer', 'p.partner_customer_id') }}
    ) as customer_key,
    p._load_date as load_date
from {{ ref('stg_partner_customer') }} as p
left join {{ ref('stg_customer') }} as m on m.phone = p.phone
