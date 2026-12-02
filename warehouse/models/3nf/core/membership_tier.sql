-- Membership tier: reference data.
select
    {{ edw_key('membership_tier', 'tier_code') }} as tier_key,
    tier_code,
    tier_name,
    rank as tier_rank,
    min_spend_12m,
    _load_date as load_date
from {{ ref('stg_membership_tier') }}
