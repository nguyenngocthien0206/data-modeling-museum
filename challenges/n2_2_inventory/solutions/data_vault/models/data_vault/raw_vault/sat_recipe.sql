-- Satellite on the recipe link: the quantity of the ingredient per unit of the product.
{{ dv_sat('recipe_hk', ['product_id', 'ingredient_id', 'effective_from'], ['quantity'], 'stg_recipe__versions') }}
