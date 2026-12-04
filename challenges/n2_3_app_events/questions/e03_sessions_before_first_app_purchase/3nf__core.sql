-- e03 on the 3NF core: a session is its logged-in customer's, else the owner's of its
-- device (settled in the EDW); the first purchase is the earliest checkout of a completed
-- order among those sessions.
with completed as (
    select order_key from sales_order where is_current and status = 'completed'
),

member_sessions as (
    select
        x.session_key,
        x.started_at,
        coalesce(x.customer_key, d.owner_customer_key) as customer_key,
        x.customer_key is null as anonymous
    from app_session as x
    inner join app_device as d on d.device_key = x.device_key
    where coalesce(x.customer_key, d.owner_customer_key) is not null
),

first_purchase as (
    select ms.customer_key, ms.started_at, e.event_at as purchased_at
    from app_event as e
    inner join completed as c on c.order_key = e.order_key
    inner join member_sessions as ms on ms.session_key = e.session_key
    where e.event_type = 'checkout'
    qualify row_number() over (partition by ms.customer_key order by e.event_at, e.event_id) = 1
)

select
    cu.customer_id,
    f.purchased_at as first_purchase_at,
    count(ms.session_key) as sessions_before,
    count(ms.session_key) filter (where ms.anonymous) as anonymous_sessions_before
from first_purchase as f
inner join customer as cu on cu.customer_key = f.customer_key
left join member_sessions as ms
    on ms.customer_key = f.customer_key and ms.started_at < f.started_at
group by cu.customer_id, f.purchased_at
