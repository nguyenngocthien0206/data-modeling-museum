-- Worked shifts at shift grain, from the shift link and the newest row of its satellite
-- (end-time corrections applied).
{{ config(
    alias='fct_shift',
    materialized='incremental',
    unique_key='shift_id',
    incremental_strategy='delete+insert'
) }}

with shifts as (
    select
        l.shift_id,
        hs.store_id,
        he.employee_id,
        s.shift_start,
        s.shift_end,
        s.load_date
    from {{ ref('link_shift') }} as l
    inner join {{ ref('sat_shift') }} as s on s.shift_hk = l.shift_hk
    inner join {{ ref('hub_store') }} as hs on hs.store_hk = l.store_hk
    inner join {{ ref('hub_employee') }} as he on he.employee_hk = l.employee_hk
    qualify row_number() over (partition by l.shift_hk order by s.load_date desc) = 1
)

select
    sh.shift_id,
    cast(strftime(sh.shift_start, '%Y%m%d') as integer) as date_key,
    st.store_key,
    e.employee_key,
    sh.store_id,
    sh.employee_id,
    sh.shift_start,
    sh.shift_end,
    cast(epoch(sh.shift_end - sh.shift_start) / 3600.0 as decimal(6, 2)) as shift_hours,
    sh.load_date
from shifts as sh
asof left join {{ ref('dv_dim_store') }} as st
    on st.store_id = sh.store_id and sh.shift_start >= st.valid_from
asof left join {{ ref('dv_dim_employee') }} as e
    on e.employee_id = sh.employee_id and sh.shift_start >= e.valid_from
{%- if is_incremental() %}
where sh.load_date > (select coalesce(max(load_date), date '1900-01-01') from {{ this }})
{%- endif %}
