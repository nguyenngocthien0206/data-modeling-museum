-- Employees, type 2: one version per row of the employee satellite (no PIT is needed for
-- a hub with a single satellite). The name is type 1, from the newest row.
{{ config(alias='dim_employee') }}

with versions as (
    select
        s.*,
        row_number() over (partition by s.employee_hk order by s.load_date) as version_number,
        last_value(s.full_name) over (
            partition by s.employee_hk order by s.load_date
            rows between unbounded preceding and unbounded following
        ) as latest_name
    from {{ ref('sat_employee') }} as s
    where s.employee_hk <> {{ dv_zero_key() }}
)

select
    h.employee_id * 1000 + v.version_number as employee_key,
    h.employee_id,
    v.latest_name as full_name,
    v.role,
    v.home_store_id,
    v.hired_on,
    v.terminated_on,
    case
        when v.version_number = 1 then timestamp '1900-01-01 00:00:00' else v.updated_at
    end as valid_from,
    coalesce(
        lead(v.updated_at) over (partition by v.employee_hk order by v.load_date),
        timestamp '9999-12-31 00:00:00'
    ) as valid_to,
    lead(v.updated_at) over (partition by v.employee_hk order by v.load_date) is null
        as is_current,
    v.version_number
from versions as v
inner join {{ ref('hub_employee') }} as h on h.employee_hk = v.employee_hk
