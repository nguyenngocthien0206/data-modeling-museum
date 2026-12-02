-- Promotion campaigns (type 1: an edited end date overwrites the old one), plus the
-- "no promotion" member that unpromoted orders reach through the bridge.
select
    {{ kimball_surrogate_key('promotion_id', 0) }} as promotion_key,
    promotion_id,
    promo_code,
    promo_name,
    promo_type,
    promo_value,
    starts_on,
    ends_on
from {{ ref('stg_promotion') }}

union all by name

select
    -1 as promotion_key,
    -1 as promotion_id,
    'NONE' as promo_code,
    'No promotion' as promo_name,
    'none' as promo_type,
    0 as promo_value,
    null as starts_on,
    null as ends_on
