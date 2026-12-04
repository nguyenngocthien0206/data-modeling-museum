-- d03 on the 3NF core: the source cross-reference says which partner ids resolved to members.
select
    'delivery_partner' as source,
    count(*) as partner_customers,
    count(*) filter (where c.customer_id is not null) as matched_to_members,
    count(*) filter (where c.customer_id is null) as new_customers
from customer_source_xref as x
inner join customer as c on c.customer_key = x.customer_key
where x.source_system = 'delivery_partner'
