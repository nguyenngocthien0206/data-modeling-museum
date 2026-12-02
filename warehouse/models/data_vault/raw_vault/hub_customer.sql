-- Hub: every customer business key from every source that carries it.
{{ dv_hub('customer_hk', ['customer_id'], [{'model': 'stg_customer__versions', 'columns': ['customer_id']}, {'model': 'stg_sales_order__versions', 'columns': ['customer_id']}]) }}
