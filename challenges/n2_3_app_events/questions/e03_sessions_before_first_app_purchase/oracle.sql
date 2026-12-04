-- e03 reference answer, straight from the raw landing.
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

-- A device belongs to the member of its earliest logged-in event.
device_owner as (
    select device_id, customer_id
    from events
    where customer_id is not null
    qualify row_number() over (partition by device_id order by event_at, event_id) = 1
),

sessions as (
    select
        session_id,
        any_value(device_id) as device_id,
        max(customer_id) as logged_in_customer_id,
        min(event_at) as started_at
    from events
    group by session_id
),

member_sessions as (
    select
        s.session_id,
        s.started_at,
        coalesce(s.logged_in_customer_id, d.customer_id) as customer_id,
        s.logged_in_customer_id is null as anonymous
    from sessions as s
    left join device_owner as d on d.device_id = s.device_id
    where coalesce(s.logged_in_customer_id, d.customer_id) is not null
),

first_purchase as (
    select ms.customer_id, ms.session_id, ms.started_at, e.event_at as purchased_at
    from events as e
    inner join orders as o on o.order_id = e.order_id and o.status = 'completed'
    inner join member_sessions as ms on ms.session_id = e.session_id
    where e.event_type = 'checkout'
    qualify row_number() over (partition by ms.customer_id order by e.event_at, e.event_id) = 1
)

select
    f.customer_id,
    f.purchased_at as first_purchase_at,
    count(ms.session_id) as sessions_before,
    count(ms.session_id) filter (where ms.anonymous) as anonymous_sessions_before
from first_purchase as f
left join member_sessions as ms
    on ms.customer_id = f.customer_id and ms.started_at < f.started_at
group by f.customer_id, f.purchased_at
order by f.customer_id
