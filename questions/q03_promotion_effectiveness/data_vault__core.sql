-- Q03 on the Data Vault core. The order promotion link is the many-to-many relationship,
-- its satellite holds each promotion's own discount; order gross comes from the line
-- satellites through the bridge and is joined to every promotion of the order.
with orders as (
    select order_hk, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

lines as (
    select order_line_hk, line_amount
    from sat_order_line
    qualify row_number() over (partition by order_line_hk order by load_date desc) = 1
),

applied as (
    select l.order_hk, l.promotion_hk, s.discount_amount
    from link_order_promotion as l
    inner join sat_order_promotion as s on s.order_promotion_hk = l.order_promotion_hk
    inner join orders as o on o.order_hk = l.order_hk
    where o.status = 'completed'
    qualify row_number() over (partition by s.order_promotion_hk order by s.load_date desc) = 1
),

order_gross as (
    select b.order_hk, sum(li.line_amount) as gross
    from bridge_order_line as b
    inner join lines as li on li.order_line_hk = b.order_line_hk
    group by b.order_hk
),

promoted_orders as (
    select a.order_hk, g.gross, g.gross - sum(a.discount_amount) as net
    from applied as a
    inner join order_gross as g on g.order_hk = a.order_hk
    group by a.order_hk, g.gross
)

select
    hp.promotion_id,
    count(distinct a.order_hk) as orders_applied,
    sum(a.discount_amount) as total_discount,
    sum(po.gross) as gross_revenue,
    sum(po.net) as net_revenue
from applied as a
inner join hub_promotion as hp on hp.promotion_hk = a.promotion_hk
inner join promoted_orders as po on po.order_hk = a.order_hk
group by hp.promotion_id

union all

select
    -1 as promotion_id,
    count(*) as orders_applied,
    sum(gross - net) as total_discount,
    sum(gross) as gross_revenue,
    sum(net) as net_revenue
from promoted_orders
