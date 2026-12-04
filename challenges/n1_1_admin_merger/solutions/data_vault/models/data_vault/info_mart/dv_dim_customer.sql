-- Members, type 2, from the customer PIT: each PIT row is a moment when the personal data,
-- the membership or the active ward changed, so each one opens a dimension version. The
-- version starts at the business time of the newest change it points to. Guest orders
-- point to the guest row, key -1.
{{ config(alias='dim_customer') }}

with versions as (
    select
        p.customer_hk,
        p.snapshot_date,
        p.ward_hk,
        pii.full_name,
        pii.phone,
        pii.email,
        pii.date_of_birth,
        pii.gender,
        pii.address_line,
        m.joined_at,
        m.tier_code,
        row_number() over (partition by p.customer_hk order by p.snapshot_date) as version_number,
        greatest(pii.updated_at, m.updated_at, w.effective_from) as changed_at
    from {{ ref('pit_customer') }} as p
    inner join {{ ref('sat_customer_pii') }} as pii
        on pii.customer_hk = p.pii_hk and pii.load_date = p.pii_load_date
    inner join {{ ref('sat_customer_membership') }} as m
        on m.customer_hk = p.membership_hk and m.load_date = p.membership_load_date
    left join {{ ref('eff_sat_customer_ward') }} as w
        on w.customer_ward_hk = p.ward_hk and w.load_date = p.ward_load_date and w.is_active
),

wards as (
    select
        l.customer_ward_hk,
        hw.ward_code,
        sw.ward_name,
        d.district_name,
        pr.province_code,
        pr.province_name
    from {{ ref('link_customer_ward') }} as l
    inner join {{ ref('hub_ward') }} as hw on hw.ward_hk = l.ward_hk
    inner join {{ ref('sat_ward') }} as sw on sw.ward_hk = l.ward_hk
    left join (
        select * from {{ ref('sat_ward_province') }}
        qualify row_number() over (partition by ward_hk order by load_date desc) = 1
    ) as swp on swp.ward_hk = l.ward_hk
    left join {{ ref('ref_district') }} as d on d.district_code = sw.district_code
    left join {{ ref('ref_province') }} as pr
        on pr.province_code = coalesce(swp.province_code, d.province_code)
    qualify row_number() over (partition by l.customer_ward_hk order by sw.load_date desc) = 1
),

members as (
    select
        h.customer_id * 1000 + v.version_number as customer_key,
        h.customer_id,
        v.full_name,
        v.phone,
        v.email,
        v.date_of_birth,
        v.gender,
        v.joined_at,
        v.tier_code,
        t.tier_name,
        t.tier_rank,
        v.address_line,
        w.ward_code,
        w.ward_name,
        w.district_name,
        w.province_code,
        w.province_name,
        case
            when v.version_number = 1 then timestamp '1900-01-01 00:00:00' else v.changed_at
        end as valid_from,
        coalesce(
            lead(v.changed_at) over (partition by v.customer_hk order by v.snapshot_date),
            timestamp '9999-12-31 00:00:00'
        ) as valid_to,
        lead(v.changed_at) over (partition by v.customer_hk order by v.snapshot_date) is null
            as is_current,
        v.version_number
    from versions as v
    inner join {{ ref('hub_customer') }} as h on h.customer_hk = v.customer_hk
    left join {{ ref('ref_membership_tier') }} as t on t.tier_code = v.tier_code
    left join wards as w on w.customer_ward_hk = v.ward_hk
),

guest as (
    select
        -1 as customer_key,
        -1 as customer_id,
        'Guest' as full_name,
        'GUEST' as tier_code,
        'Guest' as tier_name,
        0 as tier_rank,
        timestamp '1900-01-01 00:00:00' as valid_from,
        timestamp '9999-12-31 00:00:00' as valid_to,
        true as is_current,
        1 as version_number
)

select * from members
union all by name
select * from guest
