-- e02 reference answer, straight from the raw landing.
with events as (
    select *
    from landing_app_event
    qualify row_number() over (partition by event_id order by _load_date desc) = 1
),

orders as (
    select *
    from landing_sales_order
    qualify row_number() over (
        partition by order_id order by _load_date desc, updated_at desc
    ) = 1
),

lines as (
    select *
    from landing_order_line
    qualify row_number() over (
        partition by order_id, line_no order by _load_date desc, updated_at desc
    ) = 1
),

session_orders as (
    select distinct e.session_id, e.order_id
    from events as e
    inner join orders as o on o.order_id = e.order_id
    where e.event_type = 'checkout' and o.status = 'completed'
),

added as (
    select distinct session_id, product_id
    from events
    where event_type = 'add_to_cart'
),

bought as (
    select distinct a.session_id, a.product_id
    from added as a
    inner join session_orders as so on so.session_id = a.session_id
    inner join lines as l on l.order_id = so.order_id and l.product_id = a.product_id
)

select
    a.product_id,
    count(*) as sessions_added,
    count(b.session_id) as sessions_bought,
    1 - count(b.session_id) / count(*) as abandonment_rate
from added as a
left join bought as b on b.session_id = a.session_id and b.product_id = a.product_id
group by a.product_id
order by a.product_id
