-- Sales channel (type 1). Keys follow the order in which channels appear in the source, so a
-- new channel gets the next key and existing facts keep pointing to the right channel.
select
    row_number() over (order by created_at, channel_code) as channel_key,
    channel_code,
    channel_name
from {{ ref('stg_channel') }}
