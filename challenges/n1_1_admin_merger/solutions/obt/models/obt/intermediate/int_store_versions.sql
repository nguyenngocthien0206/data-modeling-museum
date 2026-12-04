-- Store history: a version per change of status, opening or closing date, with the
-- store's identity and geography from the newest version, including its province under the
-- boundaries before and after the 2025 merger.
with history as (
    {{ obt_history(ref('stg_store__versions'), 'store_id', ['status', 'opened_on', 'closed_on']) }}
)

select
    h.store_id,
    latest.store_code,
    latest.store_name,
    g.province_code,
    g.province_name,
    g.province_code_pre_2025,
    g.province_name_pre_2025,
    g.province_code_post_2025,
    g.province_name_post_2025,
    h.status,
    h.opened_on,
    h.closed_on,
    h.valid_from,
    h.valid_to,
    h.is_current,
    h.load_date,
    h.key_load_date
from history as h
inner join {{ ref('stg_store') }} as latest on latest.store_id = h.store_id
left join {{ ref('int_ward_boundaries') }} as g on g.ward_code = latest.ward_code
