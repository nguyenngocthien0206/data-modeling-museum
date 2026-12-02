-- Employees, type 2 on role, home store and employment dates; the name is type 1.
{{ config(materialized='incremental', unique_key='employee_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ kimball_changed_keys(['stg_employee__versions'], 'employee_id') }}
),

versions as (
    select *
    from {{ ref('stg_employee__versions') }}
    where employee_id in (select employee_id from changed)
),

history as (
    {{ kimball_scd2('versions', 'employee_id', [
        'role', 'home_store_id', 'hired_on', 'terminated_on'
    ]) }}
)

select
    {{ kimball_surrogate_key('h.employee_id', 'h.version_number') }} as employee_key,
    h.employee_id,
    latest.full_name,
    h.role,
    h.home_store_id,
    h.hired_on,
    h.terminated_on,
    h.valid_from,
    h.valid_to,
    h.is_current,
    h.version_number,
    h._load_date
from history as h
inner join {{ ref('stg_employee') }} as latest on latest.employee_id = h.employee_id
