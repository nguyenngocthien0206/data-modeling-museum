-- Stores, type 2: one row per record of store_status_history, with the store's identity
-- and its geography from the EDW: ward, district (none for wards created by the 2025
-- merger), province, and the province under the boundaries before and after the merger.
{{ config(alias='dim_store') }}

with history as (
    select
        *,
        row_number() over (partition by store_key order by eff_from) as version_number
    from {{ ref('store_status_history') }}
),

ward_boundaries as (
    -- Old ward: old province through its district, new province through the mapping.
    select w.ward_key, d.province_key as pre_key, nw.province_key as post_key
    from {{ ref('geo_ward') }} as w
    inner join {{ ref('geo_district') }} as d on d.district_key = w.district_key
    left join {{ ref('admin_unit_mapping') }} as m on m.old_ward_key = w.ward_key
    left join {{ ref('geo_ward') }} as nw on nw.ward_key = m.new_ward_key
    union all
    -- New ward: new province directly, old province through any old ward mapped to it.
    select w.ward_key, any_value(d.province_key) as pre_key, any_value(w.province_key) as post_key
    from {{ ref('geo_ward') }} as w
    inner join {{ ref('admin_unit_mapping') }} as m on m.new_ward_key = w.ward_key
    inner join {{ ref('geo_ward') }} as ow on ow.ward_key = m.old_ward_key
    inner join {{ ref('geo_district') }} as d on d.district_key = ow.district_key
    group by w.ward_key
)

select
    s.store_id * 1000 + h.version_number as store_key,
    s.store_id,
    s.store_code,
    s.store_name,
    s.address_line,
    w.ward_code,
    w.ward_name,
    d.district_name,
    p.province_code,
    p.province_name,
    pre.province_code as province_code_pre_2025,
    pre.province_name as province_name_pre_2025,
    post.province_code as province_code_post_2025,
    post.province_name as province_name_post_2025,
    h.opened_on,
    h.closed_on,
    h.status,
    case when h.version_number = 1 then timestamp '1900-01-01 00:00:00' else h.eff_from end
        as valid_from,
    h.eff_to as valid_to,
    h.is_current,
    h.version_number
from history as h
inner join {{ ref('store') }} as s on s.store_key = h.store_key
inner join {{ ref('geo_ward') }} as w on w.ward_key = s.ward_key
left join {{ ref('geo_district') }} as d on d.district_key = w.district_key
inner join {{ ref('geo_province') }} as p on p.province_key = coalesce(w.province_key, d.province_key)
inner join ward_boundaries as b on b.ward_key = w.ward_key
inner join {{ ref('geo_province') }} as pre on pre.province_key = b.pre_key
inner join {{ ref('geo_province') }} as post on post.province_key = b.post_key
