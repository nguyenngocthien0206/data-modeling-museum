-- Sales channel (type 1, static).
select
    row_number() over (order by channel_code) as channel_key,
    channel_code,
    channel_name
from {{ ref('stg_channel') }}
