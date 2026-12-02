-- Link: a promotion applied to an order.
{{ dv_link('order_promotion_hk', [{'key': 'order_hk', 'columns': ['order_id']}, {'key': 'promotion_hk', 'columns': ['promotion_id']}], 'stg_order_promotion__versions') }}
