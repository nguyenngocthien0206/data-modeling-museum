-- Every ward with its province, and its province under the boundaries before and after
-- the 2025 merger. An old ward belongs to a district; a ward created by the merger belongs
-- to a province directly and is reached from old wards through the government mapping.
with own as (
    select w.ward_code, w.district_code, coalesce(w.province_code, d.province_code) as province_code
    from {{ ref('stg_ward') }} as w
    left join {{ ref('stg_district') }} as d on d.district_code = w.district_code
),

boundaries as (
    select o.ward_code, o.province_code as pre_code, n.province_code as post_code
    from own as o
    left join {{ ref('stg_admin_unit_mapping') }} as m on m.old_ward_code = o.ward_code
    left join own as n on n.ward_code = m.new_ward_code
    where o.district_code is not null
    union all
    select o.ward_code, any_value(old.province_code) as pre_code, any_value(o.province_code) as post_code
    from own as o
    inner join {{ ref('stg_admin_unit_mapping') }} as m on m.new_ward_code = o.ward_code
    inner join own as old on old.ward_code = m.old_ward_code
    where o.district_code is null
    group by o.ward_code
)

select
    o.ward_code,
    o.district_code,
    o.province_code,
    p.province_name,
    b.pre_code as province_code_pre_2025,
    pre.province_name as province_name_pre_2025,
    b.post_code as province_code_post_2025,
    post.province_name as province_name_post_2025
from own as o
inner join boundaries as b on b.ward_code = o.ward_code
left join {{ ref('stg_province') }} as p on p.province_code = o.province_code
left join {{ ref('stg_province') }} as pre on pre.province_code = b.pre_code
left join {{ ref('stg_province') }} as post on post.province_code = b.post_code
