-- Shifts, newest version (end-time corrections applied).
{{ config(materialized='incremental', unique_key='shift_id', incremental_strategy='delete+insert') }}

select
    shift_id,
    store_id,
    employee_id,
    shift_start,
    shift_end,
    _load_date as load_date
from {{ ref('stg_shift') }}
{%- if is_incremental() %}
where _load_date > (select max(load_date) from {{ this }})
{%- endif %}
