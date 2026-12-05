-- H05 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- H05 on the Kimball star: one row per completed order of a member (the fact is at line
-- grain), ranked per durable customer id; guests are the unknown member row (-1).
with member_orders as (
    select distinct customer_id, order_id, ordered_at
    from fct_sales_line
    where order_status = 'completed' and customer_id <> -1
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
