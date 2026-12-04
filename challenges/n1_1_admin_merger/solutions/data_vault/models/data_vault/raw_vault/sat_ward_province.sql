-- Satellite: the province a ward belongs to directly (wards created by the 2025 merger).
-- A new satellite rather than a new column in sat_ward: satellites are additive.
{{ dv_sat('ward_hk', ['ward_code'], ['province_code'], 'stg_ward__versions') }}
