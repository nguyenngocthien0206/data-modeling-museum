-- Sales channel, from the channel reference table (type 1, static).
{{ config(alias='dim_channel') }}

select
    row_number() over (order by channel_code) as channel_key,
    channel_code,
    channel_name
from {{ ref('ref_channel') }}
