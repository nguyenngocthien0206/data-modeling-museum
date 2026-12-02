-- Q10 on the Data Vault core: the order line link (through the bridge) joined to itself
-- within an order; product ids from the product hub, the quarter from the order satellite.
with orders as (
    select order_hk, ordered_at, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

basket as (
    select distinct
        b.order_hk,
        hp.product_id,
        cast(date_trunc('quarter', o.ordered_at) as date) as quarter_start
    from bridge_order_line as b
    inner join orders as o on o.order_hk = b.order_hk
    inner join hub_product as hp on hp.product_hk = b.product_hk
    where o.status = 'completed'
),

pairs as (
    select
        a.quarter_start,
        a.product_id as product_a,
        b.product_id as product_b,
        count(*) as orders_together
    from basket as a
    inner join basket as b on b.order_hk = a.order_hk and b.product_id > a.product_id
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
