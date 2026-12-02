-- Hub: every store business key from every source that carries it.
{{ dv_hub('store_hk', ['store_id'], [{'model': 'stg_store__versions', 'columns': ['store_id']}, {'model': 'stg_sales_order__versions', 'columns': ['store_id']}, {'model': 'stg_shift__versions', 'columns': ['store_id']}, {'model': 'stg_employee__versions', 'columns': ['home_store_id']}]) }}
