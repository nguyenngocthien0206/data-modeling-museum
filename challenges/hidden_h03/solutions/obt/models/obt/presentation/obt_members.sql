-- A wide table for the membership (ADR-0004), at member version grain: one row per change
-- of tier or address, with the ward's district and province on the row. Personal
-- attributes stay out: no question needs them. The table is small, so it is rebuilt in
-- full.
select
    customer_id,
    tier_code,
    ward_code,
    district_code,
    province_code,
    province_name,
    joined_at,
    valid_from,
    valid_to,
    is_current
from {{ ref('int_customer_versions') }}
