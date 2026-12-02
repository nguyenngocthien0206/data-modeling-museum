-- A store's lifecycle over time: planned, open, closed, with its opening and closing dates.
{{ config(materialized='incremental', unique_key='store_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_store__versions'], 'store_id') }}
),

versions as (
    select *
    from {{ ref('stg_store__versions') }}
    where store_id in (select store_id from changed)
),

history as (
    {{ edw_history('versions', 'store_id', ['status', 'opened_on', 'closed_on']) }}
)

select
    {{ edw_key('store', 'store_id') }} as store_key,
    status,
    opened_on,
    closed_on,
    eff_from,
    eff_to,
    is_current,
    load_date
from history
