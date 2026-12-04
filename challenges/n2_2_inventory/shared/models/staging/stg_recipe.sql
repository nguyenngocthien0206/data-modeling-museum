-- `recipe` as it stands on the latest extract: the newest version of each key.
{{ latest_version('stg_recipe__versions', ['product_id', 'ingredient_id', 'effective_from']) }}
