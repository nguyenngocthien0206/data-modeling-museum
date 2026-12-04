-- i01 on the Data Vault core: recipe use per order line comes from the business vault
-- bridge and is valued with the computed cost satellite; cups come from the order line link
-- path, with the product's category from its satellite.
with orders as (
    select order_hk, ordered_at, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

lines as (
    select order_line_hk, quantity
    from sat_order_line
    qualify row_number() over (partition by order_line_hk order by load_date desc) = 1
),

products as (
    select product_hk, category_id
    from sat_product
    qualify row_number() over (partition by product_hk order by load_date desc) = 1
),

cups as (
    select
        hs.store_id,
        cast(date_trunc('month', o.ordered_at) as date) as month_start,
        sum(li.quantity) as cups
    from bridge_order_line as b
    inner join orders as o on o.order_hk = b.order_hk
    inner join lines as li on li.order_line_hk = b.order_line_hk
    inner join products as p on p.product_hk = b.product_hk
    inner join hub_store as hs on hs.store_hk = b.store_hk
    where o.status = 'completed' and o.ordered_at >= date '2025-07-01' and p.category_id <> 4
    group by hs.store_id, month_start
),

cost as (
    select
        hs.store_id,
        cast(date_trunc('month', u.ordered_at) as date) as month_start,
        sum(u.quantity * c.average_cost) as cost_of_goods
    from bridge_ingredient_use as u
    inner join products as p on p.product_hk = u.product_hk
    inner join hub_store as hs on hs.store_hk = u.store_hk
    asof inner join csat_ingredient_cost as c
        on c.store_hk = u.store_hk
        and c.ingredient_hk = u.ingredient_hk
        and u.ordered_at >= c.valid_from
    where p.category_id <> 4
    group by hs.store_id, month_start
)

select
    c.store_id,
    c.month_start,
    c.cups,
    k.cost_of_goods,
    k.cost_of_goods / c.cups as cost_per_cup
from cups as c
inner join cost as k on k.store_id = c.store_id and k.month_start = c.month_start
