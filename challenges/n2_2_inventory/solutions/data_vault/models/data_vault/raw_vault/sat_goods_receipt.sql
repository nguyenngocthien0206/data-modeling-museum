-- Satellite: receipt context; a supplier's unit cost correction is a new row.
{{ dv_sat('goods_receipt_hk', ['goods_receipt_id'], ['received_at', 'quantity', 'unit_cost'], 'stg_goods_receipt__versions') }}
