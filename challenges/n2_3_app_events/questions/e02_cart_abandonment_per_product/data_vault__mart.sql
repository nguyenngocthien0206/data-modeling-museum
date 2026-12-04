-- e02 on the Data Vault information mart: the same star shape as Kimball, so this SQL is
-- the same as the Kimball answer. Notes from the Kimball file:
-- e02 on the Kimball star: adds from the event fact, the session's order from the session
-- fact, and the order's products from the sales fact.
with added as (
    select distinct session_id, product_id
    from fct_app_event
    where event_type = 'add_to_cart'
),

bought as (
    select distinct a.session_id, a.product_id
    from added as a
    inner join fct_app_session as s on s.session_id = a.session_id
    inner join fct_sales_line as f
        on f.order_id = s.order_id
        and f.product_id = a.product_id
        and f.order_status = 'completed'
)

select
    a.product_id,
    count(*) as sessions_added,
    count(b.session_id) as sessions_bought,
    1 - count(b.session_id) / count(*) as abandonment_rate
from added as a
left join bought as b on b.session_id = a.session_id and b.product_id = a.product_id
group by a.product_id
