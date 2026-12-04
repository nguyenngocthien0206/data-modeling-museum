-- Member history: a version per change of tier or address, with the address's geography
-- (ward, district, province; a ward created by the 2025 merger has no district). Personal attributes are
-- taken from the newest version.
with history as (
    {{ obt_history(ref('stg_customer__versions'), 'customer_id', ['tier_code', 'ward_code', 'address_line']) }}
)

select
    h.customer_id,
    h.tier_code,
    h.ward_code,
    h.address_line,
    g.district_code,
    g.province_code,
    g.province_name,
    latest.joined_at,
    h.valid_from,
    h.valid_to,
    h.is_current,
    h.load_date,
    h.key_load_date
from history as h
inner join {{ ref('stg_customer') }} as latest on latest.customer_id = h.customer_id
left join {{ ref('int_ward_boundaries') }} as g on g.ward_code = h.ward_code
