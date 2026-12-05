-- H02 on the Data Vault core. Quarter ends are generated over the order period. Opening
-- dates on the newest store satellite row; the store's ward through its active ward link,
-- then the reference tables. The employee satellite keeps every version: the newest row
-- gives hiring and termination, the row in effect at the end of the quarter end (by
-- updated_at) gives the home store, a business key that finds its hub.
with orders as (
    select ordered_at, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

period as (
    select date_trunc('quarter', min(ordered_at)) as first_quarter, max(ordered_at) as last_order
    from orders
    where status = 'completed'
),

quarter_ends as (
    select cast(t.q + interval 3 month - interval 1 day as date) as quarter_end
    from period as p,
        unnest(generate_series(p.first_quarter, p.last_order, interval 3 month)) as t (q)
    where cast(t.q + interval 3 month - interval 1 day as date) <= cast(p.last_order as date)
),

ward_province as (
    select hw.ward_hk, p.province_code, p.province_name
    from hub_ward as hw
    inner join sat_ward as sw on sw.ward_hk = hw.ward_hk
    inner join ref_district as d on d.district_code = sw.district_code
    inner join ref_province as p on p.province_code = d.province_code
    qualify row_number() over (partition by hw.ward_hk order by sw.load_date desc) = 1
),

store_ward as (
    select l.store_hk, l.ward_hk
    from link_store_ward as l
    inner join eff_sat_store_ward as e on e.store_ward_hk = l.store_ward_hk
    qualify row_number() over (partition by l.store_hk order by e.load_date desc) = 1
        and e.is_active
),

store_province as (
    select h.store_id, s.opened_on, s.closed_on, wp.province_code, wp.province_name
    from hub_store as h
    inner join sat_store as s on s.store_hk = h.store_hk
    inner join store_ward as sw on sw.store_hk = h.store_hk
    inner join ward_province as wp on wp.ward_hk = sw.ward_hk
    qualify row_number() over (partition by h.store_hk order by s.load_date desc) = 1
),

open_stores as (
    select q.quarter_end, s.province_code, s.province_name, count(*) as stores_open
    from quarter_ends as q
    inner join store_province as s
        on s.opened_on <= q.quarter_end
        and (s.closed_on is null or s.closed_on > q.quarter_end)
    group by q.quarter_end, s.province_code, s.province_name
),

employee_now as (
    select employee_hk, hired_on, terminated_on
    from sat_employee
    qualify row_number() over (partition by employee_hk order by load_date desc) = 1
),

home_on_day as (
    select q.quarter_end, n.employee_hk, v.home_store_id
    from quarter_ends as q
    inner join employee_now as n
        on n.hired_on <= q.quarter_end
        and (n.terminated_on is null or n.terminated_on > q.quarter_end)
    inner join sat_employee as v
        on v.employee_hk = n.employee_hk
        and v.updated_at < q.quarter_end + interval 1 day
    qualify row_number() over (
        partition by q.quarter_end, n.employee_hk order by v.updated_at desc, v.load_date desc
    ) = 1
),

employed as (
    select h.quarter_end, s.province_code, s.province_name, count(*) as employees_employed
    from home_on_day as h
    inner join store_province as s on s.store_id = h.home_store_id
    group by h.quarter_end, s.province_code, s.province_name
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
