-- e03 on the Data Vault information mart: the same star shape as Kimball, so this SQL is
-- the same as the Kimball answer. Notes from the Kimball file:
-- e03 on the Kimball star: a session is its logged-in member's, else the owner's of its
-- device (the type 1 device dimension carries the stitched owner).
with completed as (
    select distinct order_id from fct_sales_line where order_status = 'completed'
),

member_sessions as (
    select
        s.session_id,
        s.started_at,
        s.order_id,
        s.order_checkout_at,
        case when s.customer_id <> -1 then s.customer_id else d.owner_customer_id end
            as customer_id,
        s.customer_id = -1 as anonymous
    from fct_app_session as s
    inner join dim_app_device as d on d.device_key = s.device_key
    where s.customer_id <> -1 or d.owner_customer_id <> -1
),

first_purchase as (
    select ms.customer_id, ms.started_at, ms.order_checkout_at as purchased_at
    from member_sessions as ms
    inner join completed as c on c.order_id = ms.order_id
    qualify row_number() over (
        partition by ms.customer_id order by ms.order_checkout_at, ms.session_id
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
