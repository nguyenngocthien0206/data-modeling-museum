-- H02 on the 3NF core. Quarter ends are generated over the order period. Opening dates
-- are on the current store status record, hiring on the employee and termination on the
-- current assignment; the home store on a quarter end is on the assignment record in
-- effect at the end of that day. Province through the normalized geography.
with period as (
    select date_trunc('quarter', min(ordered_at)) as first_quarter, max(ordered_at) as last_order
    from sales_order
    where is_current and status = 'completed'
),

quarter_ends as (
    select cast(t.q + interval 3 month - interval 1 day as date) as quarter_end
    from period as p,
        unnest(generate_series(p.first_quarter, p.last_order, interval 3 month)) as t (q)
    where cast(t.q + interval 3 month - interval 1 day as date) <= cast(p.last_order as date)
),

store_province as (
    select s.store_key, h.opened_on, h.closed_on, gp.province_code, gp.province_name
    from store as s
    inner join store_status_history as h on h.store_key = s.store_key and h.is_current
    inner join geo_ward as w on w.ward_key = s.ward_key
    inner join geo_district as d on d.district_key = w.district_key
    inner join geo_province as gp on gp.province_key = d.province_key
),

open_stores as (
    select q.quarter_end, s.province_code, s.province_name, count(*) as stores_open
    from quarter_ends as q
    inner join store_province as s
        on s.opened_on <= q.quarter_end
        and (s.closed_on is null or s.closed_on > q.quarter_end)
    group by q.quarter_end, s.province_code, s.province_name
),

employed as (
    select q.quarter_end, s.province_code, s.province_name, count(*) as employees_employed
    from quarter_ends as q
    inner join employee as e on e.hired_on <= q.quarter_end
    inner join employee_assignment_history as a_now
        on a_now.employee_key = e.employee_key
        and a_now.is_current
        and (a_now.terminated_on is null or a_now.terminated_on > q.quarter_end)
    inner join employee_assignment_history as a_then
        on a_then.employee_key = e.employee_key
        and a_then.eff_from < q.quarter_end + interval 1 day
        and a_then.eff_to >= q.quarter_end + interval 1 day
    inner join store_province as s on s.store_key = a_then.home_store_key
    group by q.quarter_end, s.province_code, s.province_name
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
