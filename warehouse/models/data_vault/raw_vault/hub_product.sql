-- Hub: every product business key from every source that carries it.
{{ dv_hub('product_hk', ['product_id'], [{'model': 'stg_product__versions', 'columns': ['product_id']}, {'model': 'stg_order_line__versions', 'columns': ['product_id']}]) }}
