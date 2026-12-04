-- e01 on the 3NF core: the session holds its store and start; its events give the funnel
-- steps; a checkout counts when its order is current and completed.
with completed as (
    select order_key from sales_order where is_current and status = 'completed'
),

sessions as (
    select
        s.store_id,
        x.started_at,
        bool_or(e.event_type = 'view_menu') as viewed,
        bool_or(e.event_type = 'add_to_cart') as added,
        bool_or(e.event_type = 'checkout') as checked_out,
        bool_or(c.order_key is not null) as ordered
    from app_session as x
    inner join store as s on s.store_key = x.store_key
    inner join app_event as e on e.session_key = x.session_key
    left join completed as c on c.order_key = e.order_key and e.event_type = 'checkout'
    group by x.session_key, s.store_id, x.started_at
)

select
    store_id,
    cast(date_trunc('week', started_at) as date) as week_start,
    count(*) as sessions,
    count(*) filter (where viewed) as viewed,
    count(*) filter (where added) as added,
    count(*) filter (where checked_out) as checked_out,
    count(*) filter (where ordered) as ordered,
    count(*) filter (where ordered) / count(*) as conversion_rate
from sessions
group by store_id, week_start
