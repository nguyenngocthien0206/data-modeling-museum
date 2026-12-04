-- d03 on the OBT intermediate layer: the partner customer building block.
select
    'delivery_partner' as source,
    count(*) as partner_customers,
    count(*) filter (where is_member) as matched_to_members,
    count(*) filter (where not is_member) as new_customers
from int_partner_customers
