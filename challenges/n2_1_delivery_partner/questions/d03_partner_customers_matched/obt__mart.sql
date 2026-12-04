-- d03 cannot be answered from the wide tables: obt_sales only knows partner customers who
-- ordered. The answer reads the intermediate building block instead.
select
    'delivery_partner' as source,
    count(*) as partner_customers,
    count(*) filter (where is_member) as matched_to_members,
    count(*) filter (where not is_member) as new_customers
from int_partner_customers
