-- e03 on the OBT wide table: the stitched member is on every row, so one row per session
-- is all it takes.
with member_sessions as (
    select
        session_id,
        session_started_at,
        session_checkout_at,
        is_session_ordered,
        member_customer_id_current as customer_id,
        not is_logged_in as anonymous
    from obt_app_events
    where is_session_first_event and member_customer_id_current is not null
),

first_purchase as (
    select customer_id, session_started_at, session_checkout_at as purchased_at
    from member_sessions
    where is_session_ordered
    qualify row_number() over (
        partition by customer_id order by session_checkout_at, session_id
    ) = 1
)

select
    f.customer_id,
    f.purchased_at as first_purchase_at,
    count(ms.session_id) as sessions_before,
    count(ms.session_id) filter (where ms.anonymous) as anonymous_sessions_before
from first_purchase as f
left join member_sessions as ms
    on ms.customer_id = f.customer_id and ms.session_started_at < f.session_started_at
group by f.customer_id, f.purchased_at
