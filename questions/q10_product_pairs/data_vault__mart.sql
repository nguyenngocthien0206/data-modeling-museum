-- Q10 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- Q10 on the Kimball star: the line-grain fact joined to itself on the order number (a
-- degenerate dimension), with the quarter from the date dimension.
with basket as (
    select distinct f.order_id, f.product_id, d.quarter_start
    from fct_sales_line as f
    inner join dim_date as d on d.date_key = f.date_key
    where f.order_status = 'completed'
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
