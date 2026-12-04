-- i03 on the Data Vault core: net revenue per line from the order line link path (order
-- discounts allocated, largest remainder) and ingredient cost per line from the business
-- vault (recipe use bridge valued with the computed cost satellite).
with orders as (
    select order_hk, ordered_at, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

lines as (
    select order_line_hk, quantity, line_amount
    from sat_order_line
    qualify row_number() over (partition by order_line_hk order by load_date desc) = 1
),

discounts as (
    select l.order_hk, s.discount_amount
    from link_order_promotion as l
    inner join sat_order_promotion as s on s.order_promotion_hk = l.order_promotion_hk
    qualify row_number() over (partition by s.order_promotion_hk order by s.load_date desc) = 1
),

sold as (
    select
        b.order_line_hk,
        b.order_hk,
        b.line_no,
        b.product_hk,
        o.ordered_at,
        li.quantity,
        li.line_amount,
        coalesce(d.discount, 0) as discount,
        sum(li.line_amount) over (partition by b.order_hk) as order_gross
    from bridge_order_line as b
    inner join orders as o on o.order_hk = b.order_hk
    inner join lines as li on li.order_line_hk = b.order_line_hk
    left join (
        select order_hk, sum(discount_amount) as discount from discounts group by order_hk
    ) as d on d.order_hk = b.order_hk
    where o.status = 'completed' and o.ordered_at >= date '2025-07-01'
),

net as (
    select
        *,
        line_amount - (discount * line_amount) // order_gross
        - case
            when row_number() over (
                partition by order_hk
                order by (discount * line_amount) % order_gross desc, line_no
            ) <= discount - sum((discount * line_amount) // order_gross)
                over (partition by order_hk)
            then 1 else 0
        end as net_amount
    from sold
),

line_cost as (
    select u.order_line_hk, sum(u.quantity * c.average_cost) as cost
    from bridge_ingredient_use as u
    asof inner join csat_ingredient_cost as c
        on c.store_hk = u.store_hk
        and c.ingredient_hk = u.ingredient_hk
        and u.ordered_at >= c.valid_from
    group by u.order_line_hk
),

per_month as (
    select
        hp.product_id,
        cast(date_trunc('month', n.ordered_at) as date) as month_start,
        sum(n.quantity) as units,
        sum(n.net_amount) as net_revenue,
        sum(coalesce(c.cost, 0)) as cost_of_goods
    from net as n
    inner join hub_product as hp on hp.product_hk = n.product_hk
    left join line_cost as c on c.order_line_hk = n.order_line_hk
    group by hp.product_id, month_start
)

select
    product_id,
    month_start,
    units,
    net_revenue,
    cost_of_goods,
    net_revenue - cost_of_goods as gross_margin,
    (net_revenue - cost_of_goods) / nullif(net_revenue, 0) as margin_share
from per_month
