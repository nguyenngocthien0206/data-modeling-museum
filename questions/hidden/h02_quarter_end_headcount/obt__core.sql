-- H02 on the OBT intermediate layer. Quarter ends are generated over the order period.
-- Store versions carry the opening dates and the province; the current employee version
-- carries hiring and termination, the version in effect at the end of the quarter end the
-- home store.
with period as (
    select date_trunc('quarter', min(ordered_at)) as first_quarter, max(ordered_at) as last_order
    from int_order_lines
    where status = 'completed'
),

quarter_ends as (
    select cast(t.q + interval 3 month - interval 1 day as date) as quarter_end
    from period as p,
        unnest(generate_series(p.first_quarter, p.last_order, interval 3 month)) as t (q)
    where cast(t.q + interval 3 month - interval 1 day as date) <= cast(p.last_order as date)
),

stores as (
    select store_id, opened_on, closed_on, province_code, province_name
    from int_store_versions
    where is_current
),

open_stores as (
    select q.quarter_end, s.province_code, s.province_name, count(*) as stores_open
    from quarter_ends as q
    inner join stores as s
        on s.opened_on <= q.quarter_end
        and (s.closed_on is null or s.closed_on > q.quarter_end)
    group by q.quarter_end, s.province_code, s.province_name
),

employed as (
    select q.quarter_end, s.province_code, s.province_name, count(*) as employees_employed
    from quarter_ends as q
    inner join int_employee_versions as e_now
        on e_now.is_current
        and e_now.hired_on <= q.quarter_end
        and (e_now.terminated_on is null or e_now.terminated_on > q.quarter_end)
    inner join int_employee_versions as e_then
        on e_then.employee_id = e_now.employee_id
        and e_then.valid_from < q.quarter_end + interval 1 day
        and e_then.valid_to >= q.quarter_end + interval 1 day
    inner join stores as s on s.store_id = e_then.home_store_id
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
