-- Worked shifts at shift grain (one employee per shift), final version after corrections.
{{ config(materialized='incremental', unique_key='shift_id', incremental_strategy='delete+insert') }}

with changed as (
    {{ kimball_changed_keys(['stg_shift__versions'], 'shift_id') }}
),

shifts as (
    select * from {{ ref('stg_shift') }}
    where shift_id in (select shift_id from changed)
)

select
    sh.shift_id,
    cast(strftime(sh.shift_start, '%Y%m%d') as integer) as date_key,
    s.store_key,
    coalesce(e.employee_key, e_first.employee_key) as employee_key,
    sh.store_id,
    sh.employee_id,
    sh.shift_start,
    sh.shift_end,
    cast(epoch(sh.shift_end - sh.shift_start) / 3600.0 as decimal(6, 2)) as shift_hours,
    sh._load_date
from shifts as sh
asof left join {{ ref('dim_store') }} as s
    on s.store_id = sh.store_id and sh.shift_start >= s.valid_from
asof left join {{ ref('dim_employee') }} as e
    on e.employee_id = sh.employee_id and sh.shift_start >= e.valid_from
-- Same early-fact rule as the sales fact: a shift on the hiring day can start before the
-- HR row is written, and takes the employee's first version.
left join {{ ref('dim_employee') }} as e_first
    on e_first.employee_id = sh.employee_id and e_first.version_number = 1
