-- Members, type 2. The EDW keeps tier and address in two separate histories; a dimension
-- row is needed for every moment either of them changes, so the two timelines are merged:
-- each change point takes the tier and the address in effect at that moment. Guest orders
-- point to the guest row, key -1.
{{ config(alias='dim_customer') }}

with change_points as (
    select customer_key, eff_from from {{ ref('customer_tier_history') }}
    union
    select customer_key, eff_from from {{ ref('customer_address_history') }}
),

versions as (
    select
        customer_key,
        eff_from,
        coalesce(
            lead(eff_from) over (partition by customer_key order by eff_from),
            timestamp '9999-12-31 00:00:00'
        ) as valid_to,
        row_number() over (partition by customer_key order by eff_from) as version_number
    from change_points
),

members as (
    select
        c.customer_id * 1000 + v.version_number as customer_key,
        c.customer_id,
        c.full_name,
        c.phone,
        c.email,
        c.date_of_birth,
        c.gender,
        c.joined_at,
        t.tier_code,
        t.tier_name,
        t.tier_rank,
        a.address_line,
        w.ward_code,
        w.ward_name,
        d.district_name,
        p.province_code,
        p.province_name,
        case when v.version_number = 1 then timestamp '1900-01-01 00:00:00' else v.eff_from end
            as valid_from,
        v.valid_to,
        v.valid_to = timestamp '9999-12-31 00:00:00' as is_current,
        v.version_number
    from versions as v
    inner join {{ ref('customer') }} as c on c.customer_key = v.customer_key
    asof left join {{ ref('customer_tier_history') }} as th
        on th.customer_key = v.customer_key and v.eff_from >= th.eff_from
    asof left join {{ ref('customer_address_history') }} as a
        on a.customer_key = v.customer_key and v.eff_from >= a.eff_from
    left join {{ ref('membership_tier') }} as t on t.tier_key = th.tier_key
    left join {{ ref('geo_ward') }} as w on w.ward_key = a.ward_key
    left join {{ ref('geo_district') }} as d on d.district_key = w.district_key
    left join {{ ref('geo_province') }} as p
        on p.province_key = coalesce(w.province_key, d.province_key)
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
