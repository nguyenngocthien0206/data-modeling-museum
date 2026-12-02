-- Q10 on the 3NF core: current order lines joined to themselves within an order, the
-- quarter from the order, product ids from the product entity.
with basket as (
    select distinct
        l.order_key,
        p.product_id,
        cast(date_trunc('quarter', o.ordered_at) as date) as quarter_start
    from order_line as l
    inner join sales_order as o on o.order_key = l.order_key
    inner join product as p on p.product_key = l.product_key
    where l.is_current and o.is_current and o.status = 'completed'
),

pairs as (
    select
        a.quarter_start,
        a.product_id as product_a,
        b.product_id as product_b,
        count(*) as orders_together
    from basket as a
    inner join basket as b on b.order_key = a.order_key and b.product_id > a.product_id
    group by a.quarter_start, a.product_id, b.product_id
)

select
    quarter_start,
    row_number() over (
        partition by quarter_start order by orders_together desc, product_a, product_b
    ) as pair_rank,
    product_a,
    product_b,
    orders_together
from pairs
qualify pair_rank <= 10
