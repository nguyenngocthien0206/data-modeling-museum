-- H01 on obt_sales. Each line holds its gross and its whole-VND share of the order
-- discount; the question wants the share before rounding, so the order's discount and
-- gross are summed back from its lines and spread again.
with lines as (
    select
        category_id,
        category_name,
        order_month_start,
        gross_amount,
        sum(discount_amount) over (partition by order_id) as order_discount,
        sum(gross_amount) over (partition by order_id) as order_gross
    from obt_sales
    where order_status = 'completed'
)

select
    category_id,
    category_name,
    order_month_start as month_start,
    sum(gross_amount)
    - sum(cast(order_discount * gross_amount / order_gross as decimal(38, 6))) as net_revenue
from lines
group by category_id, category_name, order_month_start
