-- Partner customers, conformed to members through the same-as link: members carry their
-- id, and their member profile wins.
{{ config(alias='dim_delivery_customer') }}

with partner_pii as (
    select *
    from {{ ref('sat_partner_customer_pii') }}
    qualify row_number() over (partition by partner_customer_hk order by load_date desc) = 1
),

member_pii as (
    select *
    from {{ ref('sat_customer_pii') }}
    qualify row_number() over (partition by customer_hk order by load_date desc) = 1
)

select
    cast(md5_number(hp.partner_customer_id) >> 65 as bigint) as delivery_customer_key,
    hp.partner_customer_id,
    hc.customer_id,
    coalesce(mp.full_name, pp.full_name) as full_name,
    coalesce(mp.email, pp.email) as email,
    pp.phone,
    hc.customer_id is not null as is_member
from {{ ref('hub_partner_customer') }} as hp
inner join partner_pii as pp on pp.partner_customer_hk = hp.partner_customer_hk
left join {{ ref('sal_customer') }} as sa on sa.partner_customer_hk = hp.partner_customer_hk
left join {{ ref('hub_customer') }} as hc on hc.customer_hk = sa.customer_hk
left join member_pii as mp on mp.customer_hk = sa.customer_hk
