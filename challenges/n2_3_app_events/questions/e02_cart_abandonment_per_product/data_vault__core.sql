-- e02 on the Data Vault core: adds from the event links and satellite, the session's order
-- from the session bridge, and the order's products from the order line link.
with completed as (
    select order_hk
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
        and status = 'completed'
),

added as (
    select distinct lp.app_session_hk, lp.product_hk
    from link_app_event_product as lp
    inner join link_app_event as l
        on l.app_session_hk = lp.app_session_hk and l.event_id = lp.event_id
    inner join sat_app_event as s on s.app_event_hk = l.app_event_hk
    where s.event_type = 'add_to_cart'
),

bought as (
    select distinct a.app_session_hk, a.product_hk
    from added as a
    inner join bridge_app_session as b on b.app_session_hk = a.app_session_hk
    inner join completed as c on c.order_hk = b.order_hk
    inner join link_order_line as ol
        on ol.order_hk = b.order_hk and ol.product_hk = a.product_hk
)

select
    hp.product_id,
    count(*) as sessions_added,
    count(bo.app_session_hk) as sessions_bought,
    1 - count(bo.app_session_hk) / count(*) as abandonment_rate
from added as a
inner join hub_product as hp on hp.product_hk = a.product_hk
left join bought as bo
    on bo.app_session_hk = a.app_session_hk and bo.product_hk = a.product_hk
group by hp.product_id
