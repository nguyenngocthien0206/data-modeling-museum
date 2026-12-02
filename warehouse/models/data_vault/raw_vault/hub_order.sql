-- Hub: every order business key from every source that carries it.
{{ dv_hub('order_hk', ['order_id'], [{'model': 'stg_sales_order__versions', 'columns': ['order_id']}, {'model': 'stg_order_line__versions', 'columns': ['order_id']}, {'model': 'stg_order_promotion__versions', 'columns': ['order_id']}]) }}
