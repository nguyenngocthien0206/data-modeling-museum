-- Ward: belongs to one district. The smallest unit an address or a store points to.
select
    {{ edw_key('ward', 'ward_code') }} as ward_key,
    ward_code,
    {{ edw_key('district', 'district_code') }} as district_key,
    ward_name,
    _load_date as load_date
from {{ ref('stg_ward') }}
