-- H04 reference answer, straight from the raw landing (no staging, no model).
with orders as (
    select *
    from landing_sales_order
    qualify row_number() over (
        partition by order_id order by _load_date desc, updated_at desc
    ) = 1
),

shifts as (
    select *
    from landing_shift
    qualify row_number() over (
        partition by shift_id order by _load_date desc, updated_at desc
    ) = 1
),

shift_hours as (
    select
        s.store_id,
        hour(h.hour_start) as hour_of_day,
        epoch(
            least(s.shift_end, h.hour_start + interval 1 hour)
            - greatest(s.shift_start, h.hour_start)
        ) / 3600.0 as hours
    from shifts as s,
        unnest(generate_series(
            date_trunc('hour', s.shift_start), s.shift_end - interval 1 microsecond, interval 1 hour
        )) as h (hour_start)
),

staffed as (
    select store_id, hour_of_day, sum(hours) as staff_hours
    from shift_hours
    group by store_id, hour_of_day
),

taken as (
    select store_id, hour(ordered_at) as hour_of_day, count(*) as completed_orders
    from orders
    where status = 'completed'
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
order by s.store_id, s.hour_of_day
