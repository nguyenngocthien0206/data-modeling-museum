-- Satellite on the waste link: when, how much and why.
{{ dv_sat('waste_hk', ['store_id', 'ingredient_id', 'waste_id'], ['wasted_at', 'quantity', 'reason'], 'stg_waste__versions') }}
