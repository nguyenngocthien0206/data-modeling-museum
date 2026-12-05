-- H01 on the Data Vault core: the newest row of each order, line and order promotion
-- satellite, lines tied to their order and product through the bridge, the product's
-- category from its satellite and the category reference table.
with orders as (
    select order_hk, ordered_at, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

lines as (
    select order_line_hk, line_amount
    from sat_order_line
    qualify row_number() over (partition by order_line_hk order by load_date desc) = 1
),

discounts as (
    select l.order_hk, s.discount_amount
    from link_order_promotion as l
    inner join sat_order_promotion as s on s.order_promotion_hk = l.order_promotion_hk
    qualify row_number() over (partition by s.order_promotion_hk order by s.load_date desc) = 1
),

order_discount as (
    select order_hk, sum(discount_amount) as discount
    from discounts
    group by order_hk
),

order_lines as (
    select
        b.order_hk,
        b.product_hk,
        li.line_amount,
        sum(li.line_amount) over (partition by b.order_hk) as order_gross
    from bridge_order_line as b
    inner join lines as li on li.order_line_hk = b.order_line_hk
),

products as (
    select product_hk, category_id
    from sat_product
    qualify row_number() over (partition by product_hk order by load_date desc) = 1
)

select
    r.category_id,
    r.category_name,
    cast(date_trunc('month', o.ordered_at) as date) as month_start,
    sum(ol.line_amount)
    - sum(cast(coalesce(d.discount, 0) * ol.line_amount / ol.order_gross as decimal(38, 6)))
        as net_revenue
from orders as o
inner join order_lines as ol on ol.order_hk = o.order_hk
left join order_discount as d on d.order_hk = o.order_hk
inner join products as p on p.product_hk = ol.product_hk
inner join ref_product_category as r on r.category_id = p.category_id
where o.status = 'completed'
group by r.category_id, r.category_name, month_start
