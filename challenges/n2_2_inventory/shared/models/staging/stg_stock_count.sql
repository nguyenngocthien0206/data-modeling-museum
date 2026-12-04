-- `stock_count` as it stands on the latest extract: the newest version of each key.
{{ latest_version('stg_stock_count__versions', ['store_id', 'ingredient_id', 'counted_at']) }}
