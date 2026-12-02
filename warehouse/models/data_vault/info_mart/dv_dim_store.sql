-- Stores, type 2, from the store PIT: a version per change of the store satellite or of
-- the active ward, with the geography of that ward.
{{ config(alias='dim_store') }}

with versions as (
    select
        p.store_hk,
        p.snapshot_date,
        s.store_code,
        s.store_name,
        s.address_line,
        s.opened_on,
        s.closed_on,
        s.status,
        l.ward_hk,
        row_number() over (partition by p.store_hk order by p.snapshot_date) as version_number,
        greatest(s.updated_at, w.effective_from) as changed_at
    from {{ ref('pit_store') }} as p
    inner join {{ ref('sat_store') }} as s
        on s.store_hk = p.store_hk and s.load_date = p.store_load_date
    left join {{ ref('eff_sat_store_ward') }} as w
        on w.store_ward_hk = p.ward_hk and w.load_date = p.ward_load_date and w.is_active
    left join {{ ref('link_store_ward') }} as l on l.store_ward_hk = p.ward_hk
),

wards as (
    select hw.ward_hk, hw.ward_code, sw.ward_name, d.district_name, pr.province_code, pr.province_name
    from {{ ref('hub_ward') }} as hw
    inner join {{ ref('sat_ward') }} as sw on sw.ward_hk = hw.ward_hk
    inner join {{ ref('ref_district') }} as d on d.district_code = sw.district_code
    inner join {{ ref('ref_province') }} as pr on pr.province_code = d.province_code
    qualify row_number() over (partition by hw.ward_hk order by sw.load_date desc) = 1
)

select
    h.store_id * 1000 + v.version_number as store_key,
    h.store_id,
    v.store_code,
    v.store_name,
    v.address_line,
    w.ward_code,
    w.ward_name,
    w.district_name,
    w.province_code,
    w.province_name,
    v.opened_on,
    v.closed_on,
    v.status,
    case
        when v.version_number = 1 then timestamp '1900-01-01 00:00:00' else v.changed_at
    end as valid_from,
    coalesce(
        lead(v.changed_at) over (partition by v.store_hk order by v.snapshot_date),
        timestamp '9999-12-31 00:00:00'
    ) as valid_to,
    lead(v.changed_at) over (partition by v.store_hk order by v.snapshot_date) is null
        as is_current,
    v.version_number
from versions as v
inner join {{ ref('hub_store') }} as h on h.store_hk = v.store_hk
left join wards as w on w.ward_hk = v.ward_hk
