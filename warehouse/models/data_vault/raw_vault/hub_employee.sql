-- Hub: every employee business key from every source that carries it.
{{ dv_hub('employee_hk', ['employee_id'], [{'model': 'stg_employee__versions', 'columns': ['employee_id']}, {'model': 'stg_sales_order__versions', 'columns': ['cashier_employee_id']}, {'model': 'stg_shift__versions', 'columns': ['employee_id']}]) }}
