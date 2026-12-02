-- Where a member lived over time. A move to another province is a new ward.
{{ config(materialized='incremental', unique_key='customer_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_customer__versions'], 'customer_id') }}
),

versions as (
    select *
    from {{ ref('stg_customer__versions') }}
    where customer_id in (select customer_id from changed)
),

history as (
    {{ edw_history('versions', 'customer_id', ['ward_code', 'address_line']) }}
)

select
    {{ edw_key('customer', 'customer_id') }} as customer_key,
    {{ edw_key('ward', 'ward_code') }} as ward_key,
    address_line,
    eff_from,
    eff_to,
    is_current,
    load_date
from history
