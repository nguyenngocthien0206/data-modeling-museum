-- e01 reference answer, straight from the raw landing.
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

sessions as (
    select
        e.session_id,
        any_value(e.store_id) as store_id,
        min(e.event_at) as started_at,
        bool_or(e.event_type = 'view_menu') as viewed,
        bool_or(e.event_type = 'add_to_cart') as added,
        bool_or(e.event_type = 'checkout') as checked_out,
        bool_or(e.event_type = 'checkout' and o.status = 'completed') as ordered
    from events as e
    left join orders as o on o.order_id = e.order_id
    group by e.session_id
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
order by store_id, week_start
