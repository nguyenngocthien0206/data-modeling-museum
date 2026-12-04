-- Same-as link (business vault): a partner customer is a member when their normalized phones
-- match. Identity resolution is a business rule, so it lives here, not in the raw vault;
-- rebuilt on every run from the newest personal data of both sides.
{{ config(materialized='table') }}

with members as (
    select customer_hk, phone
    from {{ ref('sat_customer_pii') }}
    where customer_hk <> {{ dv_zero_key() }}
    qualify row_number() over (partition by customer_hk order by load_date desc) = 1
),

partner_customers as (
    select partner_customer_hk, phone, load_date
    from {{ ref('sat_partner_customer_pii') }}
    where partner_customer_hk <> {{ dv_zero_key() }}
    qualify row_number() over (partition by partner_customer_hk order by load_date desc) = 1
)

select
    {{ dv_hash(['p.partner_customer_hk', 'm.customer_hk']) }} as same_as_hk,
    p.partner_customer_hk,
    m.customer_hk,
    p.load_date
from partner_customers as p
inner join members as m on m.phone = p.phone
