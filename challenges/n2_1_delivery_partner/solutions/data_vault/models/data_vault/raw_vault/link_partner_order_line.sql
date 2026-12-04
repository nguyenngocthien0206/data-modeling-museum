-- Link: a line of a partner order, with line_no as dependent child.
{{ dv_link('partner_order_line_hk', [{'key': 'partner_order_hk', 'columns': ['partner_order_id']}], 'stg_partner_order_line__versions', dependent_child=['line_no']) }}
