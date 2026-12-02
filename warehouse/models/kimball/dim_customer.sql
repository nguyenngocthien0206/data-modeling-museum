-- Members. Type 2 on membership tier and address (with geography flattened in), type 1 on
-- personal attributes (name, phone, email, birth date, gender: the latest value on every
-- row). Guest orders point to the guest row, key -1.
{{ config(materialized='incremental', unique_key='customer_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ kimball_changed_keys(['stg_customer__versions'], 'customer_id') }}
),

versions as (
    select *
    from {{ ref('stg_customer__versions') }}
    where customer_id in (select customer_id from changed)
),

history as (
    {{ kimball_scd2('versions', 'customer_id', ['tier_code', 'ward_code', 'address_line']) }}
),

members as (
    select
        {{ kimball_surrogate_key('h.customer_id', 'h.version_number') }} as customer_key,
        h.customer_id,
        latest.full_name,
        latest.phone,
        latest.email,
        latest.date_of_birth,
        latest.gender,
        h.joined_at,
        h.tier_code,
        t.tier_name,
        t.rank as tier_rank,
        h.address_line,
        h.ward_code,
        g.ward_name,
        g.district_name,
        g.province_code,
        g.province_name,
        h.valid_from,
        h.valid_to,
        h.is_current,
        h.version_number,
        h._load_date
    from history as h
    inner join {{ ref('stg_customer') }} as latest on latest.customer_id = h.customer_id
    left join {{ ref('stg_membership_tier') }} as t on t.tier_code = h.tier_code
    asof left join {{ ref('dim_geography') }} as g
        on g.ward_code = h.ward_code and h.valid_from >= g.valid_from
),

guest as (
    select
        -1 as customer_key,
        -1 as customer_id,
        'Guest' as full_name,
        null as phone,
        null as email,
        null as date_of_birth,
        null as gender,
        null as joined_at,
        'GUEST' as tier_code,
        'Guest' as tier_name,
        0 as tier_rank,
        null as address_line,
        null as ward_code,
        null as ward_name,
        null as district_name,
        null as province_code,
        null as province_name,
        timestamp '1900-01-01 00:00:00' as valid_from,
        {{ kimball_far_future() }} as valid_to,
        true as is_current,
        1 as version_number,
        null as _load_date
)

select * from members
union all by name
select * from guest
