-- d02 on obt_sales: one row per line of either source, the resolved member id or the
-- partner id, and the customer's current name on every row.
select
    coalesce('member-' || customer_id, 'partner-' || partner_customer_id) as customer_ref,
    any_value(customer_name_current) as full_name,
    coalesce(sum(net_amount) filter (where sales_source = 'pos'), 0) as pos_net,
    coalesce(sum(net_amount) filter (where sales_source = 'delivery_partner'), 0) as delivery_net,
    sum(net_amount) as total_net
from obt_sales
where order_status = 'completed'
  and (customer_id is not null or partner_customer_id is not null)
group by customer_ref
