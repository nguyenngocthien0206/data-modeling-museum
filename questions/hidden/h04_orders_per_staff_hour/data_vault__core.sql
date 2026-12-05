-- H04 on the Data Vault core: shifts from the shift link and the newest row of its
-- satellite, cut into clock hours; orders from the newest order satellite row and the
-- order-store link; both joined on the store hub key.
with shifts as (
    select l.store_hk, s.shift_start, s.shift_end
    from link_shift as l
    inner join sat_shift as s on s.shift_hk = l.shift_hk
    qualify row_number() over (partition by s.shift_hk order by s.load_date desc) = 1
),

staffed as (
    select
        s.store_hk,
        hour(h.hour_start) as hour_of_day,
        sum(
            epoch(
                least(s.shift_end, h.hour_start + interval 1 hour)
                - greatest(s.shift_start, h.hour_start)
            ) / 3600.0
        ) as staff_hours
    from shifts as s,
        unnest(generate_series(
            date_trunc('hour', s.shift_start), s.shift_end - interval 1 microsecond, interval 1 hour
        )) as h (hour_start)
    group by s.store_hk, hour_of_day
),

orders as (
    select order_hk, ordered_at, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

taken as (
    select l.store_hk, hour(o.ordered_at) as hour_of_day, count(*) as completed_orders
    from orders as o
    inner join link_order_store as l on l.order_hk = o.order_hk
    where o.status = 'completed'
    group by l.store_hk, hour_of_day
)

select
    hs.store_id,
    s.hour_of_day,
    coalesce(t.completed_orders, 0) as completed_orders,
    s.staff_hours,
    coalesce(t.completed_orders, 0) / s.staff_hours as orders_per_staff_hour
from staffed as s
inner join hub_store as hs on hs.store_hk = s.store_hk
left join taken as t on t.store_hk = s.store_hk and t.hour_of_day = s.hour_of_day
where s.staff_hours > 0
