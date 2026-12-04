-- The government mapping of the 2025 merger: every old ward to the new ward that absorbed it.
select
    {{ edw_key('ward', 'old_ward_code') }} as old_ward_key,
    {{ edw_key('ward', 'new_ward_code') }} as new_ward_key,
    effective_date,
    _load_date as load_date
from {{ ref('stg_admin_unit_mapping') }}
