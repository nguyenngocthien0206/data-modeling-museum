-- H05 on the OBT intermediate layer: one row per completed order of a member from the
-- order lines, ranked per member.
with member_orders as (
    select distinct customer_id, order_id, ordered_at
    from int_order_lines
    where status = 'completed' and customer_id is not null
),

ranked as (
    select
        customer_id,
        cast(ordered_at as date) as order_date,
        row_number() over (partition by customer_id order by ordered_at, order_id) as n
    from member_orders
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
