-- e03 on the Data Vault core: the session bridge already resolves each session to its member
-- (logged in, else the owner of its device, from the computed link `bv_device_owner`).
with completed as (
    select order_hk
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
        and status = 'completed'
),

member_sessions as (
    select
        app_session_hk,
        member_customer_hk,
        started_at,
        order_hk,
        order_checkout_at,
        customer_hk = '00000000000000000000000000000000' as anonymous
    from bridge_app_session
    where member_customer_hk <> '00000000000000000000000000000000'
),

first_purchase as (
    select ms.member_customer_hk, ms.started_at, ms.order_checkout_at as purchased_at
    from member_sessions as ms
    inner join completed as c on c.order_hk = ms.order_hk
    inner join hub_app_session as hs on hs.app_session_hk = ms.app_session_hk
    qualify row_number() over (
        partition by ms.member_customer_hk order by ms.order_checkout_at, hs.session_id
    ) = 1
)

select
    hc.customer_id,
    f.purchased_at as first_purchase_at,
    count(ms.app_session_hk) as sessions_before,
    count(ms.app_session_hk) filter (where ms.anonymous) as anonymous_sessions_before
from first_purchase as f
inner join hub_customer as hc on hc.customer_hk = f.member_customer_hk
left join member_sessions as ms
    on ms.member_customer_hk = f.member_customer_hk and ms.started_at < f.started_at
group by hc.customer_id, f.purchased_at
