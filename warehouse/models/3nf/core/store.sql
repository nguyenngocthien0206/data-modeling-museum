-- Store: the attributes that identify and locate it. Its lifecycle (status, opening and
-- closing dates) changes over time and lives in store_status_history.
select
    {{ edw_key('store', 'store_id') }} as store_key,
    store_id,
    store_code,
    store_name,
    {{ edw_key('ward', 'ward_code') }} as ward_key,
    address_line,
    _load_date as load_date
from {{ ref('stg_store') }}
