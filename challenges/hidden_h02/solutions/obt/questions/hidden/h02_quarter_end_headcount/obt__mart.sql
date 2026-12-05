-- H02 on the wide tables. Quarter ends over the order period and each store's opening
-- and current closing dates come from obt_sales, as in Q09; employees from obt_staff, the
-- version in effect at the end of the quarter end giving the home store's province.
with period as (
    select date_trunc('quarter', min(ordered_at)) as first_quarter, max(ordered_at) as last_order
    from obt_sales
    where order_status = 'completed'
),

quarter_ends as (
    select cast(t.q + interval 3 month - interval 1 day as date) as quarter_end
    from period as p,
        unnest(generate_series(p.first_quarter, p.last_order, interval 3 month)) as t (q)
    where cast(t.q + interval 3 month - interval 1 day as date) <= cast(p.last_order as date)
),

stores as (
    select distinct
        store_id,
        store_opened_on,
        store_closed_on_current,
        store_province_code,
        store_province_name
    from obt_sales
),

open_stores as (
    select
        q.quarter_end,
        s.store_province_code as province_code,
        s.store_province_name as province_name,
        count(*) as stores_open
    from quarter_ends as q
    inner join stores as s
        on s.store_opened_on <= q.quarter_end
        and (s.store_closed_on_current is null or s.store_closed_on_current > q.quarter_end)
    group by q.quarter_end, s.store_province_code, s.store_province_name
),

employed as (
    select
        q.quarter_end,
        e.home_store_province_code as province_code,
        e.home_store_province_name as province_name,
        count(*) as employees_employed
    from quarter_ends as q
    inner join obt_staff as e
        on e.hired_on <= q.quarter_end
        and (e.terminated_on_current is null or e.terminated_on_current > q.quarter_end)
        and e.valid_from < q.quarter_end + interval 1 day
        and e.valid_to >= q.quarter_end + interval 1 day
    group by q.quarter_end, e.home_store_province_code, e.home_store_province_name
)

select
    coalesce(o.quarter_end, e.quarter_end) as quarter_end,
    coalesce(o.province_code, e.province_code) as province_code,
    coalesce(o.province_name, e.province_name) as province_name,
    coalesce(o.stores_open, 0) as stores_open,
    coalesce(e.employees_employed, 0) as employees_employed
from open_stores as o
full outer join employed as e
    on e.quarter_end = o.quarter_end and e.province_code = o.province_code
