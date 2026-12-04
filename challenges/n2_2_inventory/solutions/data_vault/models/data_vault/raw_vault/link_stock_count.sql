-- Link: a stock count of an ingredient in a store, with counted_at as dependent child.
{{ dv_link('stock_count_hk', [{'key': 'store_hk', 'columns': ['store_id']}, {'key': 'ingredient_hk', 'columns': ['ingredient_id']}], 'stg_stock_count__versions', dependent_child=['counted_at']) }}
