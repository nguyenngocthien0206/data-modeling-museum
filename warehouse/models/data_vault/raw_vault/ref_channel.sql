-- Reference table: channel codes (static code list, not a hub; DV24).
{{ config(materialized='table') }}

select
    channel_code,
    channel_name,
    _load_date as load_date,
    'stg_channel' as record_source
from {{ ref('stg_channel') }}
