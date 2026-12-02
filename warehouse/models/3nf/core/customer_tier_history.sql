-- The tier a member held over time, recomputed monthly by the source.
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
    {{ edw_history('versions', 'customer_id', ['tier_code']) }}
)

select
    {{ edw_key('customer', 'customer_id') }} as customer_key,
    {{ edw_key('membership_tier', 'tier_code') }} as tier_key,
    eff_from,
    eff_to,
    is_current,
    load_date
from history
