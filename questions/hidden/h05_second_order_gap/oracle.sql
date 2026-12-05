-- H05 reference answer, straight from the raw landing (no staging, no model).
with orders as (
    select *
    from landing_sales_order
    qualify row_number() over (
        partition by order_id order by _load_date desc, updated_at desc
    ) = 1
),

ranked as (
    select
        customer_id,
        cast(ordered_at as date) as order_date,
        row_number() over (partition by customer_id order by ordered_at, order_id) as n
    from orders
    where status = 'completed' and customer_id is not null
),

gaps as (
    select
        customer_id,
        date_diff('day', min(order_date) filter (where n = 1), min(order_date) filter (where n = 2))
            as days
    from ranked
    where n <= 2
    group by customer_id
    having count(*) = 2
)

select
    days // 7 as weeks_after,
    count(*) as members,
    count(*) / sum(count(*)) over () as share
from gaps
group by weeks_after
order by weeks_after
