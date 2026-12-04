-- e02 on the OBT wide table: every add carries whether its session bought the product.
select
    product_id,
    count(distinct session_id) as sessions_added,
    count(distinct session_id) filter (where bought_in_session) as sessions_bought,
    1 - count(distinct session_id) filter (where bought_in_session)
        / count(distinct session_id) as abandonment_rate
from obt_app_events
where event_type = 'add_to_cart'
group by product_id
