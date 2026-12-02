-- One wide table for the workforce process, at shift grain (ADR-0004): the shift, the
-- employee as they were at the shift start (as-was) and now (as-is), and the store.
-- Incremental: a shift is rewritten when it changes or when its employee or store gets a
-- new version.
{{ config(materialized='incremental', unique_key='shift_id', incremental_strategy='delete+insert') }}

{%- set watermark -%}
    (select coalesce(max(load_date), date '1900-01-01') from {{ this }})
{%- endset %}

with shifts as (
    select *
    from {{ ref('int_shifts') }}
    {%- if is_incremental() %}
    where load_date > {{ watermark }}
        or employee_id in (
            select employee_id from {{ ref('int_employee_versions') }}
            where key_load_date > {{ watermark }}
        )
        or store_id in (
            select store_id from {{ ref('int_store_versions') }}
            where key_load_date > {{ watermark }}
        )
    {%- endif %}
)

select
    sh.shift_id,
    sh.shift_start,
    sh.shift_end,
    cast(epoch(sh.shift_end - sh.shift_start) / 3600.0 as decimal(6, 2)) as shift_hours,
    cast(sh.shift_start as date) as shift_date,
    cast(date_trunc('month', sh.shift_start) as date) as shift_month_start,

    sh.employee_id,
    e_now.full_name as employee_name,
    e_then.role as employee_role_at_shift,
    e_now.role as employee_role_current,
    e_then.home_store_id as employee_home_store_id_at_shift,
    e_now.home_store_id as employee_home_store_id_current,

    sh.store_id,
    s_now.store_code,
    s_now.store_name,
    s_now.province_code as store_province_code,
    s_now.province_name as store_province_name,

    greatest(sh.load_date, e_now.key_load_date, s_now.key_load_date) as load_date
from shifts as sh
left join {{ ref('int_employee_versions') }} as e_then
    on e_then.employee_id = sh.employee_id
    and sh.shift_start >= e_then.valid_from and sh.shift_start < e_then.valid_to
left join {{ ref('int_employee_versions') }} as e_now
    on e_now.employee_id = sh.employee_id and e_now.is_current
left join {{ ref('int_store_versions') }} as s_now
    on s_now.store_id = sh.store_id and s_now.is_current
