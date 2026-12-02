-- Worked shifts, every landed version (an end time fix is a new version).
{{ config(materialized='incremental', unique_key='shift_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_shift__versions'], 'shift_id') }}
),

versions as (
    select *
    from {{ ref('stg_shift__versions') }}
    where shift_id in (select shift_id from changed)
),

kept as (
    {{ edw_versions('versions', ['shift_id']) }}
)

select
    {{ edw_key('shift', 'shift_id') }} as shift_key,
    shift_id,
    {{ edw_key('store', 'store_id') }} as store_key,
    {{ edw_key('employee', 'employee_id') }} as employee_key,
    shift_start,
    shift_end,
    created_at,
    updated_at,
    _load_date as load_date,
    is_current,
    superseded_at
from kept
