-- Promotion campaign. Edited end dates overwrite the old value, as in the source: no
-- question needs the dates a campaign was planned with (see the checklist, N04).
select
    {{ edw_key('promotion', 'promotion_id') }} as promotion_key,
    promotion_id,
    promo_code,
    promo_name,
    promo_type,
    promo_value,
    starts_on,
    ends_on,
    _load_date as load_date
from {{ ref('stg_promotion') }}
