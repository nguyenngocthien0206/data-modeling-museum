-- H02 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- H02 on the Kimball star. Quarter ends come from the date dimension, limited to the
-- order period. Opening and employment dates are on the current rows; the home store on
-- a quarter end is on the employee version in effect at the end of that day (type 2).
with period as (
    select min(d.calendar_date) as first_day, max(d.calendar_date) as last_day
    from fct_sales_line as f
    inner join dim_date as d on d.date_key = f.date_key
    where f.order_status = 'completed'
),

quarter_ends as (
    select distinct cast(d.quarter_start + interval 3 month - interval 1 day as date) as quarter_end
    from dim_date as d
    cross join period as p
    where d.quarter_start + interval 3 month - interval 1 day between p.first_day and p.last_day
),

open_stores as (
    select q.quarter_end, s.province_code, s.province_name, count(*) as stores_open
    from quarter_ends as q
    inner join dim_store as s
        on s.is_current
        and s.opened_on <= q.quarter_end
        and (s.closed_on is null or s.closed_on > q.quarter_end)
    group by q.quarter_end, s.province_code, s.province_name
),

employed as (
    select q.quarter_end, s.province_code, s.province_name, count(*) as employees_employed
    from quarter_ends as q
    inner join dim_employee as e_now
        on e_now.is_current
        and e_now.hired_on <= q.quarter_end
        and (e_now.terminated_on is null or e_now.terminated_on > q.quarter_end)
    inner join dim_employee as e_then
        on e_then.employee_id = e_now.employee_id
        and e_then.valid_from < q.quarter_end + interval 1 day
        and e_then.valid_to >= q.quarter_end + interval 1 day
    inner join dim_store as s on s.store_id = e_then.home_store_id and s.is_current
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
