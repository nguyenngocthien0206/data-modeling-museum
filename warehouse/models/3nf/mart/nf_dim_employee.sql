-- Employees, type 2: one row per assignment record (home store, role, termination).
{{ config(alias='dim_employee') }}

with history as (
    select
        *,
        row_number() over (partition by employee_key order by eff_from) as version_number
    from {{ ref('employee_assignment_history') }}
)

select
    e.employee_id * 1000 + h.version_number as employee_key,
    e.employee_id,
    e.full_name,
    h.role,
    s.store_id as home_store_id,
    e.hired_on,
    h.terminated_on,
    case when h.version_number = 1 then timestamp '1900-01-01 00:00:00' else h.eff_from end
        as valid_from,
    h.eff_to as valid_to,
    h.is_current,
    h.version_number
from history as h
inner join {{ ref('employee') }} as e on e.employee_key = h.employee_key
inner join {{ ref('store') }} as s on s.store_key = h.home_store_key
