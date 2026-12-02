-- Reference table: district codes (static code list, not a hub; DV24).
{{ config(materialized='table') }}

select
    district_code,
    province_code,
    district_name,
    _load_date as load_date,
    'stg_district' as record_source
from {{ ref('stg_district') }}
