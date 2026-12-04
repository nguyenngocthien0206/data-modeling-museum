-- e01 on the OBT wide table: one row per session through is_session_first_event.
select
    store_id,
    session_week_start as week_start,
    count(*) as sessions,
    count(*) filter (where session_views > 0) as viewed,
    count(*) filter (where session_adds > 0) as added,
    count(*) filter (where session_checkouts > 0) as checked_out,
    count(*) filter (where is_session_ordered) as ordered,
    count(*) filter (where is_session_ordered) / count(*) as conversion_rate
from obt_app_events
where is_session_first_event
group by store_id, session_week_start
