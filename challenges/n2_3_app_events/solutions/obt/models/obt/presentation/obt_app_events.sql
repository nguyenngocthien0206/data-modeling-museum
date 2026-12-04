-- One wide table for the app process, at event grain (ADR-0004): one row per tap. Every
-- row carries its session (funnel steps, stitched member, the order and whether it was
-- completed), its store and its product, so funnel, cart and journey questions read this
-- table alone. `is_session_first_event` marks one row per session for anything
-- session-level. `bought_in_session` answers, on an add, whether the session's completed
-- order holds that product.
--
-- Incremental: a session is rewritten when one of its events lands, when its device gets an
-- owner (the stitched member moves), when its order changes (the status moves), and when
-- the store or a product it touched gets a new version (the as-is columns move).
{{ config(materialized='incremental', unique_key='session_id', incremental_strategy='delete+insert') }}

{%- set watermark -%}
    (select coalesce(max(load_date), date '1900-01-01') from {{ this }})
{%- endset %}

with orders as (
    select order_id, any_value(status) as status, max(load_date) as load_date
    from {{ ref('int_order_lines') }}
    group by order_id
),

changed as (
    select session_id from {{ ref('int_app_sessions') }}
    {%- if is_incremental() %}
    where load_date > {{ watermark }}
        or device_id in (
            select device_id from {{ ref('int_device_owners') }} where load_date > {{ watermark }}
        )
        or order_id in (select order_id from orders where load_date > {{ watermark }})
        or store_id in (
            select store_id from {{ ref('int_store_versions') }}
            where key_load_date > {{ watermark }}
        )
    union
    select session_id from {{ ref('stg_app_event') }}
    where product_id in (
            select product_id from {{ ref('int_product_versions') }}
            where key_load_date > {{ watermark }}
        )
    {%- endif %}
),

sessions as (
    select
        s.*,
        o.owner_customer_id,
        r.status as order_status,
        coalesce(r.status = 'completed', false) as is_session_ordered,
        greatest(s.load_date, coalesce(o.load_date, s.load_date), coalesce(r.load_date, s.load_date))
            as session_load_date
    from {{ ref('int_app_sessions') }} as s
    left join {{ ref('int_device_owners') }} as o on o.device_id = s.device_id
    left join orders as r on r.order_id = s.order_id
    where s.session_id in (select session_id from changed)
),

bought as (
    select distinct order_id, product_id
    from {{ ref('int_order_lines') }}
    where status = 'completed'
)

select
    e.event_id,
    e.event_type,
    e.event_at,
    cast(e.event_at as date) as event_date,
    e.received_at,
    e.quantity,
    e.order_id,
    row_number() over (partition by e.session_id order by e.event_at, e.event_id) = 1
        as is_session_first_event,

    e.session_id,
    s.started_at as session_started_at,
    s.ended_at as session_ended_at,
    cast(s.started_at as date) as session_date,
    cast(date_trunc('week', s.started_at) as date) as session_week_start,
    s.events as session_events,
    s.views as session_views,
    s.adds as session_adds,
    s.removes as session_removes,
    s.checkouts as session_checkouts,
    s.order_id as session_order_id,
    s.order_status as session_order_status_current,
    s.is_session_ordered,
    s.checkout_at as session_checkout_at,
    case
        when e.event_type = 'add_to_cart' then b.product_id is not null
    end as bought_in_session,

    s.device_id,
    s.customer_id,
    s.customer_id is not null as is_logged_in,
    s.owner_customer_id as device_owner_customer_id_current,
    coalesce(s.customer_id, s.owner_customer_id) as member_customer_id_current,

    s.store_id,
    st.store_code,
    st.store_name,
    st.province_code as store_province_code,
    st.province_name as store_province_name,

    e.product_id,
    p.sku,
    p.product_name,
    p.category_name,
    p.size,

    greatest(
        s.session_load_date,
        st.key_load_date,
        coalesce(max(p.key_load_date) over (partition by e.session_id), s.session_load_date)
    ) as load_date
from {{ ref('stg_app_event') }} as e
inner join sessions as s on s.session_id = e.session_id
left join bought as b on b.order_id = s.order_id and b.product_id = e.product_id
left join {{ ref('int_store_versions') }} as st on st.store_id = s.store_id and st.is_current
left join {{ ref('int_product_versions') }} as p on p.product_id = e.product_id and p.is_current
