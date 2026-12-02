-- Link: a shift, employee at a store, with shift_id as dependent child.
{{ dv_link('shift_hk', [{'key': 'employee_hk', 'columns': ['employee_id']}, {'key': 'store_hk', 'columns': ['store_id']}], 'stg_shift__versions', dependent_child=['shift_id']) }}
