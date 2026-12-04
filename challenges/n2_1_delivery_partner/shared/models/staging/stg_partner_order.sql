-- `partner_order` as it stands on the latest extract: the newest version of each key.
{{ latest_version('stg_partner_order__versions', ['partner_order_id']) }}
