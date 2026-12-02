-- Sales channel. A type 1 dimension can reuse the EDW warehouse key as its own key.
{{ config(alias='dim_channel') }}

select channel_key, channel_code, channel_name
from {{ ref('channel') }}
