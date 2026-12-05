-- H04 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- H04 on the Kimball star: drill across the sales and shift facts at store and clock
-- hour, a grain neither fact is built at. Each shift is cut into the clock hours it
-- covers; orders are counted once each (the fact is at line grain).
with staffed as (
    select
        s.store_id,
        hour(h.hour_start) as hour_of_day,
        sum(
            epoch(
                least(s.shift_end, h.hour_start + interval 1 hour)
                - greatest(s.shift_start, h.hour_start)
            ) / 3600.0
        ) as staff_hours
    from fct_shift as s,
        unnest(generate_series(
            date_trunc('hour', s.shift_start), s.shift_end - interval 1 microsecond, interval 1 hour
        )) as h (hour_start)
    group by s.store_id, hour_of_day
),

taken as (
    select store_id, hour(ordered_at) as hour_of_day, count(distinct order_id) as completed_orders
    from fct_sales_line
    where order_status = 'completed'
    group by store_id, hour_of_day
)

select
    s.store_id,
    s.hour_of_day,
    coalesce(t.completed_orders, 0) as completed_orders,
    s.staff_hours,
    coalesce(t.completed_orders, 0) / s.staff_hours as orders_per_staff_hour
from staffed as s
left join taken as t on t.store_id = s.store_id and t.hour_of_day = s.hour_of_day
where s.staff_hours > 0
