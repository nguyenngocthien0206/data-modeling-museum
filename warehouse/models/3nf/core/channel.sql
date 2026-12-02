-- Sales channel: reference data.
select
    {{ edw_key('channel', 'channel_code') }} as channel_key,
    channel_code,
    channel_name,
    _load_date as load_date
from {{ ref('stg_channel') }}
