-- Link: a goods receipt delivers an ingredient to a store.
{{ dv_link('goods_receipt_link_hk', [{'key': 'goods_receipt_hk', 'columns': ['goods_receipt_id']}, {'key': 'store_hk', 'columns': ['store_id']}, {'key': 'ingredient_hk', 'columns': ['ingredient_id']}], 'stg_goods_receipt__versions') }}
