-- H04 on the 3NF core: the current shifts cut into the clock hours they cover, the
-- current completed orders counted per store and hour, joined on the store warehouse key.
with staffed as (
    select
        s.store_key,
        hour(h.hour_start) as hour_of_day,
        sum(
            epoch(
                least(s.shift_end, h.hour_start + interval 1 hour)
                - greatest(s.shift_start, h.hour_start)
            ) / 3600.0
        ) as staff_hours
    from shift as s,
        unnest(generate_series(
            date_trunc('hour', s.shift_start), s.shift_end - interval 1 microsecond, interval 1 hour
        )) as h (hour_start)
    where s.is_current
    group by s.store_key, hour_of_day
),

taken as (
    select store_key, hour(ordered_at) as hour_of_day, count(*) as completed_orders
    from sales_order
    where is_current and status = 'completed'
    group by store_key, hour_of_day
)

select
    st.store_id,
    s.hour_of_day,
    coalesce(t.completed_orders, 0) as completed_orders,
    s.staff_hours,
    coalesce(t.completed_orders, 0) / s.staff_hours as orders_per_staff_hour
from staffed as s
inner join store as st on st.store_key = s.store_key
left join taken as t on t.store_key = s.store_key and t.hour_of_day = s.hour_of_day
where s.staff_hours > 0
