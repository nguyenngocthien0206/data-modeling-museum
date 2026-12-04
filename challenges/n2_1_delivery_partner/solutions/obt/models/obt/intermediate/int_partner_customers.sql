-- Delivery partner customers with identity resolved: a partner customer whose normalized
-- phone is a member's is that member, and the member's profile wins.
select
    p.partner_customer_id,
    m.customer_id,
    coalesce(m.full_name, p.full_name) as full_name,
    m.customer_id is not null as is_member,
    p._load_date as load_date
from {{ ref('stg_partner_customer') }} as p
left join {{ ref('stg_customer') }} as m on m.phone = p.phone
