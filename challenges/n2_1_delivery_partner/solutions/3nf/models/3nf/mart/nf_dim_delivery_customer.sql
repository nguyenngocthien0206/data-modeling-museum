-- Partner customers for the mart, from the EDW's integrated customer and its source
-- cross-reference: members carry their id, and their member profile.
{{ config(alias='dim_delivery_customer') }}

select
    cast(md5_number(x.source_customer_id) >> 65 as bigint) as delivery_customer_key,
    x.source_customer_id as partner_customer_id,
    c.customer_id,
    c.full_name,
    c.email,
    c.phone,
    c.customer_id is not null as is_member
from {{ ref('customer_source_xref') }} as x
inner join {{ ref('customer') }} as c on c.customer_key = x.customer_key
where x.source_system = 'delivery_partner'
