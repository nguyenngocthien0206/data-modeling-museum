-- `app_event` as it stands on the latest extract: the newest version of each event. Events
-- never change, so the newest extract alone decides.
select *
from {{ ref('stg_app_event__versions') }}
qualify row_number() over (partition by event_id order by _load_date desc) = 1
