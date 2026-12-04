-- e01 on the OBT intermediate layer: the session block holds the funnel steps; an order
-- counts when the corrected order lines say completed.
with completed as (
    select distinct order_id from int_order_lines where status = 'completed'
)

select
    s.store_id,
    cast(date_trunc('week', s.started_at) as date) as week_start,
    count(*) as sessions,
    count(*) filter (where s.views > 0) as viewed,
    count(*) filter (where s.adds > 0) as added,
    count(*) filter (where s.checkouts > 0) as checked_out,
    count(c.order_id) as ordered,
    count(c.order_id) / count(*) as conversion_rate
from int_app_sessions as s
left join completed as c on c.order_id = s.order_id
group by s.store_id, cast(date_trunc('week', s.started_at) as date)
