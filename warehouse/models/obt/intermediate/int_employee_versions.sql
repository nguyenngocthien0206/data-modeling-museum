-- Employee history: a version per change of role, home store or termination date.
with history as (
    {{ obt_history(ref('stg_employee__versions'), 'employee_id', ['role', 'home_store_id', 'terminated_on']) }}
)

select
    h.employee_id,
    latest.full_name,
    h.role,
    h.home_store_id,
    latest.hired_on,
    h.terminated_on,
    h.valid_from,
    h.valid_to,
    h.is_current,
    h.load_date,
    h.key_load_date
from history as h
inner join {{ ref('stg_employee') }} as latest on latest.employee_id = h.employee_id
