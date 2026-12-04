-- Q02 on obt_sales: as-was and as-is are two columns side by side.
select
    'at_order' as perspective,
    coalesce(customer_tier_at_order, 'GUEST') as tier_code,
    sum(net_amount) as net_revenue
from obt_sales
where order_status = 'completed' and sales_source = 'pos'
group by tier_code

union all

select
    'current' as perspective,
    coalesce(customer_tier_current, 'GUEST') as tier_code,
    sum(net_amount) as net_revenue
from obt_sales
where order_status = 'completed' and sales_source = 'pos'
group by tier_code
