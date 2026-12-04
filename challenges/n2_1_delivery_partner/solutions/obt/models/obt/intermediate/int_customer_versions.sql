-- Member history: a version per change of tier or address, with the address's geography
-- (ward, district, province; the base data never renames them). Personal attributes are
-- taken from the newest version.
with history as (
    {{ obt_history(ref('stg_customer__versions'), 'customer_id', ['tier_code', 'ward_code', 'address_line']) }}
)

select
    h.customer_id,
    h.tier_code,
    h.ward_code,
    h.address_line,
    d.district_code,
    p.province_code,
    p.province_name,
    latest.full_name,
    latest.joined_at,
    h.valid_from,
    h.valid_to,
    h.is_current,
    h.load_date,
    h.key_load_date
from history as h
inner join {{ ref('stg_customer') }} as latest on latest.customer_id = h.customer_id
left join {{ ref('stg_ward') }} as w on w.ward_code = h.ward_code
left join {{ ref('stg_district') }} as d on d.district_code = w.district_code
left join {{ ref('stg_province') }} as p on p.province_code = d.province_code
