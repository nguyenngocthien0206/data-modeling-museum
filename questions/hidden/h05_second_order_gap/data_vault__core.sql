-- H05 on the Data Vault core: the newest order satellite row, the member through the
-- order-customer link, the order id from the order hub for the tie-break.
with orders as (
    select order_hk, ordered_at, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

ranked as (
    select
        l.customer_hk,
        cast(o.ordered_at as date) as order_date,
        row_number() over (partition by l.customer_hk order by o.ordered_at, h.order_id) as n
    from orders as o
    inner join link_order_customer as l on l.order_hk = o.order_hk
    inner join hub_order as h on h.order_hk = o.order_hk
    where o.status = 'completed'
),

gaps as (
    select
        customer_hk,
        date_diff('day', min(order_date) filter (where n = 1), min(order_date) filter (where n = 2))
            as days
    from ranked
    where n <= 2
    group by customer_hk
    having count(*) = 2
)

select
    days // 7 as weeks_after,
    count(*) as members,
    count(*) / sum(count(*)) over () as share
from gaps
group by weeks_after
