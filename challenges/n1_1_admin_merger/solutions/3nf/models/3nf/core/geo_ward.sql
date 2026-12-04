-- Ward: the smallest unit an address or a store points to. Before the 2025 merger a ward
-- belongs to a district; wards created by the merger belong to a province directly, so a
-- ward has exactly one of district_key and province_key.
select
    {{ edw_key('ward', 'ward_code') }} as ward_key,
    ward_code,
    {{ edw_key('district', 'district_code') }} as district_key,
    {{ edw_key('province', 'province_code') }} as province_key,
    ward_name,
    _load_date as load_date
from {{ ref('stg_ward') }}
