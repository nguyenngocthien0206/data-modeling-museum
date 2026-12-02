-- Promotion campaigns (type 1: the newest satellite row), plus the "no promotion" member
-- that unpromoted orders reach through the bridge.
{{ config(alias='dim_promotion') }}

select
    h.promotion_id * 1000 as promotion_key,
    h.promotion_id,
    s.promo_code,
    s.promo_name,
    s.promo_type,
    s.promo_value,
    s.starts_on,
    s.ends_on
from {{ ref('hub_promotion') }} as h
inner join {{ ref('sat_promotion') }} as s on s.promotion_hk = h.promotion_hk
qualify row_number() over (partition by h.promotion_hk order by s.load_date desc) = 1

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
