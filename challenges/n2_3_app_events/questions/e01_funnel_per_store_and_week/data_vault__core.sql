-- e01 on the Data Vault core: the session bridge holds the funnel steps of each session; an
-- order counts when the newest row of its satellite says completed.
with completed as (
    select order_hk
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
        and status = 'completed'
)

select
    hs.store_id,
    cast(date_trunc('week', b.started_at) as date) as week_start,
    count(*) as sessions,
    count(*) filter (where b.views > 0) as viewed,
    count(*) filter (where b.adds > 0) as added,
    count(*) filter (where b.checkouts > 0) as checked_out,
    count(c.order_hk) as ordered,
    count(c.order_hk) / count(*) as conversion_rate
from bridge_app_session as b
inner join hub_store as hs on hs.store_hk = b.store_hk
left join completed as c on c.order_hk = b.order_hk
group by hs.store_id, cast(date_trunc('week', b.started_at) as date)
