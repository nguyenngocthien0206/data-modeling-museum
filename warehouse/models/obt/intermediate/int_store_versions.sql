-- Store history: a version per change of status, opening or closing date, with the
-- store's identity and geography from the newest version.
with history as (
    {{ obt_history(ref('stg_store__versions'), 'store_id', ['status', 'opened_on', 'closed_on']) }}
)

select
    h.store_id,
    latest.store_code,
    latest.store_name,
    p.province_code,
    p.province_name,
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
left join {{ ref('stg_ward') }} as w on w.ward_code = latest.ward_code
left join {{ ref('stg_district') }} as d on d.district_code = w.district_code
left join {{ ref('stg_province') }} as p on p.province_code = d.province_code
