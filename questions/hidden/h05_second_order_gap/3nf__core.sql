-- H05 on the 3NF core: the current completed orders of members, ranked per member.
with ranked as (
    select
        customer_key,
        cast(ordered_at as date) as order_date,
        row_number() over (partition by customer_key order by ordered_at, order_key) as n
    from sales_order
    where is_current and status = 'completed' and customer_key is not null
),

gaps as (
    select
        customer_key,
        date_diff('day', min(order_date) filter (where n = 1), min(order_date) filter (where n = 2))
            as days
    from ranked
    where n <= 2
    group by customer_key
    having count(*) = 2
)

select
    days // 7 as weeks_after,
    count(*) as members,
    count(*) / sum(count(*)) over () as share
from gaps
group by weeks_after
