-- H01 on the 3NF core: current orders and lines, the order discount from the current
-- order promotions spread over the lines, then up from product to its category.
with lines as (
    select
        o.order_key,
        o.ordered_at,
        l.product_key,
        l.line_amount,
        sum(l.line_amount) over (partition by o.order_key) as order_gross
    from sales_order as o
    inner join order_line as l on l.order_key = o.order_key and l.is_current
    where o.is_current and o.status = 'completed'
),

discount as (
    select order_key, sum(discount_amount) as amount
    from order_promotion
    where is_current
    group by order_key
)

select
    c.category_id,
    c.category_name,
    cast(date_trunc('month', l.ordered_at) as date) as month_start,
    sum(l.line_amount)
    - sum(cast(coalesce(d.amount, 0) * l.line_amount / l.order_gross as decimal(38, 6)))
        as net_revenue
from lines as l
left join discount as d on d.order_key = l.order_key
inner join product as p on p.product_key = l.product_key
inner join product_category as c on c.category_key = p.category_key
group by c.category_id, c.category_name, month_start
