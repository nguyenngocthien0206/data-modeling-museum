-- e02 on the 3NF core: adds from the events, the session's completed order from its
-- checkout, the order's products from the current order lines.
with completed as (
    select order_key from sales_order where is_current and status = 'completed'
),

added as (
    select distinct session_key, product_key
    from app_event
    where event_type = 'add_to_cart'
),

session_orders as (
    select distinct e.session_key, e.order_key
    from app_event as e
    inner join completed as c on c.order_key = e.order_key
    where e.event_type = 'checkout'
),

bought as (
    select distinct a.session_key, a.product_key
    from added as a
    inner join session_orders as so on so.session_key = a.session_key
    inner join order_line as l
        on l.order_key = so.order_key and l.product_key = a.product_key and l.is_current
)

select
    p.product_id,
    count(*) as sessions_added,
    count(b.session_key) as sessions_bought,
    1 - count(b.session_key) / count(*) as abandonment_rate
from added as a
inner join product as p on p.product_key = a.product_key
left join bought as b on b.session_key = a.session_key and b.product_key = a.product_key
group by p.product_id
