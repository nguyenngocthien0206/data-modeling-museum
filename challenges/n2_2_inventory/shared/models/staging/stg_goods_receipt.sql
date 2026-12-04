-- `goods_receipt` as it stands on the latest extract: the newest version of each key.
{{ latest_version('stg_goods_receipt__versions', ['goods_receipt_id']) }}
