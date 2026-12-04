-- Stores, type 2, from the store PIT: a version per change of the store satellite or of
-- the active ward, with the geography of that ward and its province under the boundaries
-- before and after the 2025 merger.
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
    -- Ward attributes from their newest satellite rows. An old ward reaches its province
    -- through its district; a ward created by the 2025 merger carries it directly.
    select
        hw.ward_hk,
        hw.ward_code,
        sw.ward_name,
        d.district_name,
        coalesce(swp.province_code, d.province_code) as province_code
    from {{ ref('hub_ward') }} as hw
    inner join (
        select * from {{ ref('sat_ward') }}
        qualify row_number() over (partition by ward_hk order by load_date desc) = 1
    ) as sw on sw.ward_hk = hw.ward_hk
    left join (
        select * from {{ ref('sat_ward_province') }}
        qualify row_number() over (partition by ward_hk order by load_date desc) = 1
    ) as swp on swp.ward_hk = hw.ward_hk
    left join {{ ref('ref_district') }} as d on d.district_code = sw.district_code
),

boundaries as (
    -- Old ward: its own province before the merger, the new ward's province after it.
    -- New ward: the province of any old ward mapped to it before, its own after.
    select
        w.ward_hk,
        coalesce(any_value(old_ward.province_code) filter (where w.district_name is null), w.province_code)
            as province_code_pre_2025,
        coalesce(any_value(new_ward.province_code) filter (where w.district_name is not null), w.province_code)
            as province_code_post_2025
    from wards as w
    left join {{ ref('link_ward_mapping') }} as m_out on m_out.old_ward_hk = w.ward_hk
    left join wards as new_ward on new_ward.ward_hk = m_out.new_ward_hk
    left join {{ ref('link_ward_mapping') }} as m_in on m_in.new_ward_hk = w.ward_hk
    left join wards as old_ward on old_ward.ward_hk = m_in.old_ward_hk
    group by w.ward_hk, w.district_name, w.province_code
),

ward_geography as (
    select
        w.*,
        pr.province_name,
        b.province_code_pre_2025,
        pre.province_name as province_name_pre_2025,
        b.province_code_post_2025,
        post.province_name as province_name_post_2025
    from wards as w
    inner join boundaries as b on b.ward_hk = w.ward_hk
    left join {{ ref('ref_province') }} as pr on pr.province_code = w.province_code
    left join {{ ref('ref_province') }} as pre on pre.province_code = b.province_code_pre_2025
    left join {{ ref('ref_province') }} as post on post.province_code = b.province_code_post_2025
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
    w.province_code_pre_2025,
    w.province_name_pre_2025,
    w.province_code_post_2025,
    w.province_name_post_2025,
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
left join ward_geography as w on w.ward_hk = v.ward_hk
