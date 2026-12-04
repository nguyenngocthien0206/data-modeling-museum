-- d03 reference answer, straight from the raw landing.
with members as (
    select
        customer_id,
        full_name,
        case
            when regexp_replace(phone, '[^0-9]', '', 'g') like '84%'
                and length(regexp_replace(phone, '[^0-9]', '', 'g')) = 11
            then '0' || substr(regexp_replace(phone, '[^0-9]', '', 'g'), 3)
            else regexp_replace(phone, '[^0-9]', '', 'g')
        end as phone_key
    from landing_customer
    qualify row_number() over (
        partition by customer_id order by _load_date desc, updated_at desc
    ) = 1
),

partner_customers as (
    select
        partner_customer_id,
        full_name,
        case
            when regexp_replace(phone, '[^0-9]', '', 'g') like '84%'
                and length(regexp_replace(phone, '[^0-9]', '', 'g')) = 11
            then '0' || substr(regexp_replace(phone, '[^0-9]', '', 'g'), 3)
            else regexp_replace(phone, '[^0-9]', '', 'g')
        end as phone_key
    from landing_partner_customer
    qualify row_number() over (
        partition by partner_customer_id order by _load_date desc, updated_at desc
    ) = 1
),

resolved as (
    -- Identity: the normalized phone. A partner customer with a member's phone is that member.
    select p.partner_customer_id, p.full_name as partner_name, m.customer_id, m.full_name as member_name
    from partner_customers as p
    left join members as m on m.phone_key = p.phone_key
)

select
    'delivery_partner' as source,
    count(*) as partner_customers,
    count(customer_id) as matched_to_members,
    count(*) - count(customer_id) as new_customers
from resolved
