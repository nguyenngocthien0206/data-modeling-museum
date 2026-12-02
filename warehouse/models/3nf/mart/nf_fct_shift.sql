-- Worked shifts at shift grain, current versions from the EDW (corrections applied).
{{ config(
    alias='fct_shift',
    materialized='incremental',
    unique_key='shift_id',
    incremental_strategy='delete+insert'
) }}

with shifts as (
    select
        sh.shift_id,
        s.store_id,
        e.employee_id,
        sh.shift_start,
        sh.shift_end,
        sh.load_date
    from {{ ref('shift') }} as sh
    inner join {{ ref('store') }} as s on s.store_key = sh.store_key
    inner join {{ ref('employee') }} as e on e.employee_key = sh.employee_key
    where sh.is_current
    {%- if is_incremental() %}
        and sh.load_date > (select coalesce(max(load_date), date '1900-01-01') from {{ this }})
    {%- endif %}
)

select
    sh.shift_id,
    cast(strftime(sh.shift_start, '%Y%m%d') as integer) as date_key,
    s.store_key,
    e.employee_key,
    sh.store_id,
    sh.employee_id,
    sh.shift_start,
    sh.shift_end,
    cast(epoch(sh.shift_end - sh.shift_start) / 3600.0 as decimal(6, 2)) as shift_hours,
    sh.load_date
from shifts as sh
asof left join {{ ref('nf_dim_store') }} as s
    on s.store_id = sh.store_id and sh.shift_start >= s.valid_from
asof left join {{ ref('nf_dim_employee') }} as e
    on e.employee_id = sh.employee_id and sh.shift_start >= e.valid_from
