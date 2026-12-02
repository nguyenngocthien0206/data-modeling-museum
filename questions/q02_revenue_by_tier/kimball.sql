-- Q02 on the Kimball star. As-was: the customer version on the fact row (type 2).
-- As-is: the durable customer id on the fact, joined to the current row (type 7).
select
    'at_order' as perspective,
    c.tier_code,
    sum(f.net_amount) as net_revenue
from fct_sales_line as f
inner join dim_customer as c on c.customer_key = f.customer_key
where f.order_status = 'completed'
group by c.tier_code

union all

select
    'current' as perspective,
    c.tier_code,
    sum(f.net_amount) as net_revenue
from fct_sales_line as f
inner join dim_customer as c on c.customer_id = f.customer_id and c.is_current
where f.order_status = 'completed'
group by c.tier_code
