-- Sales channel, from the channel reference table (type 1). Keys follow the order in which
-- channels were loaded, so a new channel gets the next key and existing facts keep theirs.
{{ config(alias='dim_channel') }}

select
    row_number() over (order by load_date, channel_code) as channel_key,
    channel_code,
    channel_name
from {{ ref('ref_channel') }}
