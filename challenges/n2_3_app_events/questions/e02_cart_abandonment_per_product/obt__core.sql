-- e02 on the OBT intermediate layer: the products each session added, against the lines of
-- its completed order.
with added as (
    select session_id, order_id, unnest(added_product_ids) as product_id
    from int_app_sessions
),

bought as (
    select distinct order_id, product_id from int_order_lines where status = 'completed'
)

select
    a.product_id,
    count(*) as sessions_added,
    count(b.order_id) as sessions_bought,
    1 - count(b.order_id) / count(*) as abandonment_rate
from added as a
left join bought as b on b.order_id = a.order_id and b.product_id = a.product_id
group by a.product_id
