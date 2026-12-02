-- Where and as what an employee worked over time, and when the employment ended.
{{ config(materialized='incremental', unique_key='employee_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_employee__versions'], 'employee_id') }}
),

versions as (
    select *
    from {{ ref('stg_employee__versions') }}
    where employee_id in (select employee_id from changed)
),

history as (
    {{ edw_history('versions', 'employee_id', ['home_store_id', 'role', 'terminated_on']) }}
)

select
    {{ edw_key('employee', 'employee_id') }} as employee_key,
    {{ edw_key('store', 'home_store_id') }} as home_store_key,
    role,
    terminated_on,
    eff_from,
    eff_to,
    is_current,
    load_date
from history
