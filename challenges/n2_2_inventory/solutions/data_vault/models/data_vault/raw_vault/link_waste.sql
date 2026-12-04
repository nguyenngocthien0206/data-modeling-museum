-- Link: a waste record of an ingredient in a store, with waste_id as dependent child.
{{ dv_link('waste_hk', [{'key': 'store_hk', 'columns': ['store_id']}, {'key': 'ingredient_hk', 'columns': ['ingredient_id']}], 'stg_waste__versions', dependent_child=['waste_id']) }}
