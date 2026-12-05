-- H05 on obt_sales: one row per completed order of a member through the first-line flag,
-- ranked per member.
with ranked as (
    select
        customer_id,
        order_date,
        row_number() over (partition by customer_id order by ordered_at, order_id) as n
    from obt_sales
    where order_status = 'completed' and is_order_first_line and customer_id is not null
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
