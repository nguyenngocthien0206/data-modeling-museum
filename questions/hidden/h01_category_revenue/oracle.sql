-- H01 reference answer, straight from the raw landing (no staging, no model).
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

promotions as (
    select *
    from landing_order_promotion
    qualify row_number() over (
        partition by order_id, promotion_id order by _load_date desc, updated_at desc
    ) = 1
),

products as (
    select *
    from landing_product
    qualify row_number() over (
        partition by product_id order by _load_date desc, updated_at desc
    ) = 1
),

categories as (
    select *
    from landing_product_category
    qualify row_number() over (partition by category_id order by _load_date desc) = 1
),

discount as (
    select order_id, sum(discount_amount) as amount
    from promotions
    group by order_id
),

completed_lines as (
    select
        o.order_id,
        o.ordered_at,
        l.product_id,
        l.line_amount,
        coalesce(d.amount, 0) as order_discount,
        sum(l.line_amount) over (partition by o.order_id) as order_gross
    from orders as o
    inner join lines as l on l.order_id = o.order_id
    left join discount as d on d.order_id = o.order_id
    where o.status = 'completed'
),

shares as (
    select
        product_id,
        ordered_at,
        line_amount,
        cast(order_discount * line_amount / order_gross as decimal(38, 6)) as discount_share
    from completed_lines
)

select
    c.category_id,
    c.category_name,
    cast(date_trunc('month', s.ordered_at) as date) as month_start,
    sum(s.line_amount) - sum(s.discount_share) as net_revenue
from shares as s
inner join products as p on p.product_id = s.product_id
inner join categories as c on c.category_id = p.category_id
group by c.category_id, c.category_name, month_start
order by c.category_id, month_start
