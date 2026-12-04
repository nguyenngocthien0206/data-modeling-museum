-- `partner_customer` as it stands on the latest extract: the newest version of each key.
{{ latest_version('stg_partner_customer__versions', ['partner_customer_id']) }}
