-- Ward-grain geography, type 2. Maintained once here and flattened into dim_store and
-- dim_customer (Kimball: flattened many-to-one hierarchies). District and province names
-- are taken as they stood when the ward version started; all three levels follow the same
-- type 2 convention, so the first version of each is valid from the beginning of time.
--
-- Since the 2025 merger a ward belongs either to a district (old wards) or straight to a
-- province (new wards). Every row also carries both boundary hierarchies, so any report
-- can choose: the province before the merger and the province after it (type 3 style
-- attributes, from the government mapping).
with wards as (
    {{ kimball_scd2(ref('stg_ward__versions'), 'ward_code', ['ward_name', 'district_code', 'province_code']) }}
),

districts as (
    {{ kimball_scd2(ref('stg_district__versions'), 'district_code', ['district_name', 'province_code']) }}
),

provinces as (
    {{ kimball_scd2(ref('stg_province__versions'), 'province_code', ['province_name']) }}
),

boundaries as (
    -- Old ward: old province through its district, new province through the mapping.
    select
        w.ward_code,
        d.province_code as province_code_pre_2025,
        new_ward.province_code as province_code_post_2025
    from {{ ref('stg_ward') }} as w
    inner join {{ ref('stg_district') }} as d on d.district_code = w.district_code
    left join {{ ref('stg_admin_unit_mapping') }} as m on m.old_ward_code = w.ward_code
    left join {{ ref('stg_ward') }} as new_ward on new_ward.ward_code = m.new_ward_code
    union all
    -- New ward: new province directly, old province through any old ward mapped to it.
    select
        w.ward_code,
        any_value(d.province_code) as province_code_pre_2025,
        any_value(w.province_code) as province_code_post_2025
    from {{ ref('stg_ward') }} as w
    inner join {{ ref('stg_admin_unit_mapping') }} as m on m.new_ward_code = w.ward_code
    inner join {{ ref('stg_ward') }} as old_ward on old_ward.ward_code = m.old_ward_code
    inner join {{ ref('stg_district') }} as d on d.district_code = old_ward.district_code
    group by w.ward_code
)

select
    {{ kimball_surrogate_key('w.ward_code', 'w.version_number') }} as geography_key,
    w.ward_code,
    w.ward_name,
    w.district_code,
    d.district_name,
    coalesce(w.province_code, d.province_code) as province_code,
    p.province_name,
    b.province_code_pre_2025,
    pre.province_name as province_name_pre_2025,
    coalesce(b.province_code_post_2025, coalesce(w.province_code, d.province_code))
        as province_code_post_2025,
    coalesce(post.province_name, p.province_name) as province_name_post_2025,
    w.valid_from,
    w.valid_to,
    w.is_current,
    w.version_number,
    w._load_date
from wards as w
asof left join districts as d
    on d.district_code = w.district_code and w.valid_from >= d.valid_from
asof left join provinces as p
    on p.province_code = coalesce(w.province_code, d.province_code)
    and w.valid_from >= p.valid_from
left join boundaries as b on b.ward_code = w.ward_code
left join {{ ref('stg_province') }} as pre on pre.province_code = b.province_code_pre_2025
left join {{ ref('stg_province') }} as post on post.province_code = b.province_code_post_2025
