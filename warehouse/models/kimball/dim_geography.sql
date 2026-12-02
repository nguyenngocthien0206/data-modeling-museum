-- Ward-grain geography, type 2. Maintained once here and flattened into dim_store and
-- dim_customer (Kimball: flattened many-to-one hierarchies). District and province names
-- are taken as they stood when the ward version started; all three levels follow the same
-- type 2 convention, so the first version of each is valid from the beginning of time.
with wards as (
    {{ kimball_scd2(ref('stg_ward__versions'), 'ward_code', ['ward_name', 'district_code']) }}
),

districts as (
    {{ kimball_scd2(ref('stg_district__versions'), 'district_code', ['district_name', 'province_code']) }}
),

provinces as (
    {{ kimball_scd2(ref('stg_province__versions'), 'province_code', ['province_name']) }}
)

select
    {{ kimball_surrogate_key('w.ward_code', 'w.version_number') }} as geography_key,
    w.ward_code,
    w.ward_name,
    w.district_code,
    d.district_name,
    d.province_code,
    p.province_name,
    w.valid_from,
    w.valid_to,
    w.is_current,
    w.version_number,
    w._load_date
from wards as w
asof left join districts as d
    on d.district_code = w.district_code and w.valid_from >= d.valid_from
asof left join provinces as p
    on p.province_code = d.province_code and w.valid_from >= p.valid_from
