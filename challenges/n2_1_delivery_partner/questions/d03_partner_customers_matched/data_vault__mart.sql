-- d03 on the Data Vault information mart: the same SQL as on the Kimball star.
select
    'delivery_partner' as source,
    count(*) as partner_customers,
    count(*) filter (where is_member) as matched_to_members,
    count(*) filter (where not is_member) as new_customers
from dim_delivery_customer
