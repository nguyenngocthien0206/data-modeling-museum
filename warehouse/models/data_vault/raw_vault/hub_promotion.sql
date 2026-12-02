-- Hub: every promotion business key from every source that carries it.
{{ dv_hub('promotion_hk', ['promotion_id'], [{'model': 'stg_promotion__versions', 'columns': ['promotion_id']}, {'model': 'stg_order_promotion__versions', 'columns': ['promotion_id']}]) }}
