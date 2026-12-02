-- Province: reference data, one row per province code.
select
    {{ edw_key('province', 'province_code') }} as province_key,
    province_code,
    province_name,
    _load_date as load_date
from {{ ref('stg_province') }}
