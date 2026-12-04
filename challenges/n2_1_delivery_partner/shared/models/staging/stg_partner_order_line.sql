-- `partner_order_line` as it stands on the latest extract: the newest version of each key.
{{ latest_version('stg_partner_order_line__versions', ['partner_order_id', 'line_no']) }}
