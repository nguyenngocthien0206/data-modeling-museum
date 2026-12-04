-- Hub: every goods receipt id.
{{ dv_hub('goods_receipt_hk', ['goods_receipt_id'], [{'model': 'stg_goods_receipt__versions', 'columns': ['goods_receipt_id']}]) }}
