-- Customers of the delivery partner, conformed to the member dimension: a partner customer
-- whose normalized phone is a member's carries that member's durable id, and the member
-- system's name and email win. Type 1: the partner's profile has no history worth keeping.
select
    cast(md5_number(p.partner_customer_id) >> 65 as bigint) as delivery_customer_key,
    p.partner_customer_id,
    m.customer_id,
    coalesce(m.full_name, p.full_name) as full_name,
    coalesce(m.email, p.email) as email,
    p.phone,
    m.customer_id is not null as is_member,
    p.signed_up_at
from {{ ref('stg_partner_customer') }} as p
left join {{ ref('stg_customer') }} as m on m.phone = p.phone
