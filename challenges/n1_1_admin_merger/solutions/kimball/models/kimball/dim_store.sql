-- Stores, type 2 on every attribute (status and ward above all), with geography flattened
-- in as it stood when each version started, including the province under the boundaries
-- before and after the 2025 merger.
{{ config(materialized='incremental', unique_key='store_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ kimball_changed_keys(['stg_store__versions'], 'store_id') }}
),

versions as (
    select *
    from {{ ref('stg_store__versions') }}
    where store_id in (select store_id from changed)
),

history as (
    {{ kimball_scd2('versions', 'store_id', [
        'store_code', 'store_name', 'ward_code', 'address_line',
        'opened_on', 'closed_on', 'status'
    ]) }}
)

select
    {{ kimball_surrogate_key('h.store_id', 'h.version_number') }} as store_key,
    h.store_id,
    h.store_code,
    h.store_name,
    h.address_line,
    h.ward_code,
    g.ward_name,
    g.district_name,
    g.province_code,
    g.province_name,
    g.province_code_pre_2025,
    g.province_name_pre_2025,
    g.province_code_post_2025,
    g.province_name_post_2025,
    h.opened_on,
    h.closed_on,
    h.status,
    h.valid_from,
    h.valid_to,
    h.is_current,
    h.version_number,
    h._load_date
from history as h
asof left join {{ ref('dim_geography') }} as g
    on g.ward_code = h.ward_code and h.valid_from >= g.valid_from
