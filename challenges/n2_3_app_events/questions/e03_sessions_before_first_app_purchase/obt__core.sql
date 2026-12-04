-- e03 on the OBT intermediate layer: a session is its logged-in member's, else the owner's
-- of its device.
with completed as (
    select distinct order_id from int_order_lines where status = 'completed'
),

member_sessions as (
    select
        s.session_id,
        s.started_at,
        s.order_id,
        s.checkout_at,
        coalesce(s.customer_id, o.owner_customer_id) as customer_id,
        s.customer_id is null as anonymous
    from int_app_sessions as s
    left join int_device_owners as o on o.device_id = s.device_id
    where coalesce(s.customer_id, o.owner_customer_id) is not null
),

first_purchase as (
    select ms.customer_id, ms.started_at, ms.checkout_at as purchased_at
    from member_sessions as ms
    inner join completed as c on c.order_id = ms.order_id
    qualify row_number() over (
        partition by ms.customer_id order by ms.checkout_at, ms.session_id
    ) = 1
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
