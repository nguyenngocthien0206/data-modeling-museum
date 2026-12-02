-- Multivalued promotion bridge, from the order promotion link and the newest row of its
-- satellite. A group is the set of promotions of one order, weighted by each promotion's
-- share of the order discount; the group key is the order id. Group -1 is "no promotion".
{{ config(
    alias='bridge_promotion_group',
    materialized='incremental',
    unique_key='promotion_group_key',
    incremental_strategy='delete+insert'
) }}

with current_promotions as (
    select l.order_hk, l.promotion_hk, s.discount_amount, s.load_date
    from {{ ref('link_order_promotion') }} as l
    inner join {{ ref('sat_order_promotion') }} as s on s.order_promotion_hk = l.order_promotion_hk
    {%- if is_incremental() %}
    where l.order_hk in (
        select l2.order_hk
        from {{ ref('link_order_promotion') }} as l2
        inner join {{ ref('sat_order_promotion') }} as s2
            on s2.order_promotion_hk = l2.order_promotion_hk
        where s2.load_date > (select coalesce(max(load_date), date '1900-01-01') from {{ this }})
    )
    {%- endif %}
    qualify row_number() over (partition by l.order_promotion_hk order by s.load_date desc) = 1
)

select
    o.order_id as promotion_group_key,
    p.promotion_id * 1000 as promotion_key,
    p.promotion_id,
    case
        when sum(cp.discount_amount) over (partition by cp.order_hk) = 0
        then 1.0 / count(*) over (partition by cp.order_hk)
        else cp.discount_amount * 1.0 / sum(cp.discount_amount) over (partition by cp.order_hk)
    end as weighting_factor,
    max(cp.load_date) over (partition by cp.order_hk) as load_date
from current_promotions as cp
inner join {{ ref('hub_order') }} as o on o.order_hk = cp.order_hk
inner join {{ ref('hub_promotion') }} as p on p.promotion_hk = cp.promotion_hk

union all by name

select
    -1 as promotion_group_key,
    -1 as promotion_key,
    -1 as promotion_id,
    1.0 as weighting_factor,
    null as load_date
