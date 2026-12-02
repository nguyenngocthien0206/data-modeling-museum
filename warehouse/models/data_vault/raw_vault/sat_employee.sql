-- Satellite: employee attributes (home_store_id kept as delivered, see the checklist).
{{ dv_sat('employee_hk', ['employee_id'], ['full_name', 'role', 'home_store_id', 'hired_on', 'terminated_on'], 'stg_employee__versions') }}
