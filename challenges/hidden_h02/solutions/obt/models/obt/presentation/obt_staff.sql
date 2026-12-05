-- A wide table for the workforce roster (ADR-0004), at employee version grain: one row per
-- change of role, home store or termination date, with the home store's attributes on the
-- row and the employment dates as they stand now. The table is small, so it is rebuilt in
-- full.
select
    e.employee_id,
    e.full_name as employee_name,
    e.role,
    e.home_store_id,
    s.store_code as home_store_code,
    s.store_name as home_store_name,
    s.province_code as home_store_province_code,
    s.province_name as home_store_province_name,
    e.hired_on,
    e_now.terminated_on as terminated_on_current,
    e.valid_from,
    e.valid_to,
    e.is_current
from {{ ref('int_employee_versions') }} as e
inner join {{ ref('int_employee_versions') }} as e_now
    on e_now.employee_id = e.employee_id and e_now.is_current
left join {{ ref('int_store_versions') }} as s
    on s.store_id = e.home_store_id and s.is_current
