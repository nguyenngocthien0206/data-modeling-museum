-- Reference table: membership tier codes (static code list, not a hub; DV24).
{{ config(materialized='table') }}

select
    tier_code,
    tier_name,
    rank as tier_rank,
    min_spend_12m,
    _load_date as load_date,
    'stg_membership_tier' as record_source
from {{ ref('stg_membership_tier') }}
