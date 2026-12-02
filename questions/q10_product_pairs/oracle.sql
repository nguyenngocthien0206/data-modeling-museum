-- Q10 reference answer, straight from the raw landing (no staging, no model).
with orders as (
    select *
    from landing_sales_order
    qualify row_number() over (
        partition by order_id order by _load_date desc, updated_at desc
    ) = 1
),

lines as (
    select *
    from landing_order_line
    qualify row_number() over (
        partition by order_id, line_no order by _load_date desc, updated_at desc
    ) = 1
),

basket as (
    select distinct
        l.order_id,
        l.product_id,
        cast(date_trunc('quarter', o.ordered_at) as date) as quarter_start
    from lines as l
    inner join orders as o on o.order_id = l.order_id
    where o.status = 'completed'
),

pairs as (
    select
        a.quarter_start,
        a.product_id as product_a,
        b.product_id as product_b,
        count(*) as orders_together
    from basket as a
    inner join basket as b on b.order_id = a.order_id and b.product_id > a.product_id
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
order by quarter_start, pair_rank
