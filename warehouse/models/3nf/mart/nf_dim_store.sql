-- Stores, type 2: one row per record of store_status_history, with the store's identity
-- and its geography (ward, district, province) joined in from the EDW.
{{ config(alias='dim_store') }}

with history as (
    select
        *,
        row_number() over (partition by store_key order by eff_from) as version_number
    from {{ ref('store_status_history') }}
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
inner join {{ ref('geo_district') }} as d on d.district_key = w.district_key
inner join {{ ref('geo_province') }} as p on p.province_key = d.province_key
