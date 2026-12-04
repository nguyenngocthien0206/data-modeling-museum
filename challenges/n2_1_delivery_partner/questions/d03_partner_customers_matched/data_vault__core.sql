-- d03 on the Data Vault core: every partner customer hub key, and which have a same-as link.
select
    'delivery_partner' as source,
    count(*) as partner_customers,
    count(sa.customer_hk) as matched_to_members,
    count(*) - count(sa.customer_hk) as new_customers
from hub_partner_customer as h
left join sal_customer as sa on sa.partner_customer_hk = h.partner_customer_hk
