-- H02 reference answer, straight from the raw landing (no staging, no model).
with orders as (
    select *
    from landing_sales_order
    qualify row_number() over (
        partition by order_id order by _load_date desc, updated_at desc
    ) = 1
),

quarter_ends as (
    select cast(q + interval 3 month - interval 1 day as date) as quarter_end
    from (
        select
            date_trunc('quarter', min(ordered_at)) as first_quarter,
            max(ordered_at) as last_order
        from orders
        where status = 'completed'
    ) as period,
        unnest(generate_series(first_quarter, last_order, interval 3 month)) as t (q)
    where cast(q + interval 3 month - interval 1 day as date) <= cast(last_order as date)
),

stores as (
    select *
    from landing_store
    qualify row_number() over (
        partition by store_id order by _load_date desc, updated_at desc
    ) = 1
),

ward_province as (
    select w.ward_code, p.province_code, p.province_name
    from (
        select * from landing_ward
        qualify row_number() over (partition by ward_code order by _load_date desc) = 1
    ) as w
    inner join (
        select * from landing_district
        qualify row_number() over (partition by district_code order by _load_date desc) = 1
    ) as d on d.district_code = w.district_code
    inner join (
        select * from landing_province
        qualify row_number() over (partition by province_code order by _load_date desc) = 1
    ) as p on p.province_code = d.province_code
),

store_province as (
    select s.store_id, s.opened_on, s.closed_on, wp.province_code, wp.province_name
    from stores as s
    inner join ward_province as wp on wp.ward_code = s.ward_code
),

employees_final as (
    select *
    from landing_employee
    qualify row_number() over (
        partition by employee_id order by _load_date desc, updated_at desc
    ) = 1
),

employee_versions as (
    select *
    from landing_employee
    qualify row_number() over (
        partition by employee_id, updated_at order by _load_date desc
    ) = 1
),

open_stores as (
    select q.quarter_end, s.province_code, s.province_name, count(*) as stores_open
    from quarter_ends as q
    inner join store_province as s
        on s.opened_on <= q.quarter_end
        and (s.closed_on is null or s.closed_on > q.quarter_end)
    group by q.quarter_end, s.province_code, s.province_name
),

home_on_day as (
    select q.quarter_end, f.employee_id, v.home_store_id
    from quarter_ends as q
    inner join employees_final as f
        on f.hired_on <= q.quarter_end
        and (f.terminated_on is null or f.terminated_on > q.quarter_end)
    inner join employee_versions as v
        on v.employee_id = f.employee_id
        and v.updated_at < q.quarter_end + interval 1 day
    qualify row_number() over (
        partition by q.quarter_end, f.employee_id order by v.updated_at desc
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
order by quarter_end, province_code
