-- Q10 on the OBT intermediate layer: corrected order lines joined to themselves.
with basket as (
    select distinct
        order_id,
        product_id,
        cast(date_trunc('quarter', ordered_at) as date) as quarter_start
    from int_order_lines
    where status = 'completed'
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
