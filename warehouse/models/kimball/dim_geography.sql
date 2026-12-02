-- Ward-grain geography, type 2. Maintained once here and flattened into dim_store and
-- dim_customer (Kimball: flattened many-to-one hierarchies). District and province names
-- are taken as they stood when the ward version started.
with wards as (
    {{ kimball_scd2(ref('stg_ward__versions'), 'ward_code', ['ward_name', 'district_code']) }}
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
asof left join {{ ref('stg_district__versions') }} as d
    on d.district_code = w.district_code and w.valid_from >= d.updated_at
asof left join {{ ref('stg_province__versions') }} as p
    on p.province_code = d.province_code and w.valid_from >= p.updated_at
