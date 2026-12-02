-- Employee: identity and hire date. Home store, role and termination change over time and
-- live in employee_assignment_history.
select
    {{ edw_key('employee', 'employee_id') }} as employee_key,
    employee_id,
    full_name,
    hired_on,
    _load_date as load_date
from {{ ref('stg_employee') }}
