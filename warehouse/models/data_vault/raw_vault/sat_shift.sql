-- Satellite on the shift link: start and end, end-time fixes as new rows.
{{ dv_sat('shift_hk', ['employee_id', 'store_id', 'shift_id'], ['shift_start', 'shift_end'], 'stg_shift__versions') }}
