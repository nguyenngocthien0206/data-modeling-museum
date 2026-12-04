-- d03 on the Kimball star: the conformed delivery customer dimension knows who is a member.
select
    'delivery_partner' as source,
    count(*) as partner_customers,
    count(*) filter (where is_member) as matched_to_members,
    count(*) filter (where not is_member) as new_customers
from dim_delivery_customer
