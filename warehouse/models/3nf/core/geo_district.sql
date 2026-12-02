-- District: belongs to one province.
select
    {{ edw_key('district', 'district_code') }} as district_key,
    district_code,
    {{ edw_key('province', 'province_code') }} as province_key,
    district_name,
    _load_date as load_date
from {{ ref('stg_district') }}
