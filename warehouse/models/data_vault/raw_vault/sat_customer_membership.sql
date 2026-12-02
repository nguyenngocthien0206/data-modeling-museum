-- Satellite: a member's tier, which changes monthly.
{{ dv_sat('customer_hk', ['customer_id'], ['tier_code', 'joined_at'], 'stg_customer__versions') }}
