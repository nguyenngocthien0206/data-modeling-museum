-- Reference table: province codes (static code list, not a hub; DV24).
{{ config(materialized='table') }}

select
    province_code,
    province_name,
    _load_date as load_date,
    'stg_province' as record_source
from {{ ref('stg_province') }}
