-- Link: a recipe row, product to ingredient, with effective_from as dependent child.
{{ dv_link('recipe_hk', [{'key': 'product_hk', 'columns': ['product_id']}, {'key': 'ingredient_hk', 'columns': ['ingredient_id']}], 'stg_recipe__versions', dependent_child=['effective_from']) }}
