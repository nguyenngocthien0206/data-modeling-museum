-- Multivalued promotion bridge, from the current order promotions in the EDW. A group is
-- the set of promotions of one order, weighted by each promotion's share of the order
-- discount; the group key is the order id. Group -1 is "no promotion".
{{ config(
    alias='bridge_promotion_group',
    materialized='incremental',
    unique_key='promotion_group_key',
    incremental_strategy='delete+insert'
) }}

with changed as (
    select order_key
    from {{ ref('order_promotion') }}
    {%- if is_incremental() %}
    where load_date > (select coalesce(max(load_date), date '1900-01-01') from {{ this }})
    {%- endif %}
),

current_promotions as (
    select order_key, promotion_key, discount_amount, load_date
    from {{ ref('order_promotion') }}
    where is_current and order_key in (select order_key from changed)
)

select
    o.order_id as promotion_group_key,
    cp.promotion_key,
    p.promotion_id,
    case
        when sum(cp.discount_amount) over (partition by cp.order_key) = 0
        then 1.0 / count(*) over (partition by cp.order_key)
        else cp.discount_amount * 1.0 / sum(cp.discount_amount) over (partition by cp.order_key)
    end as weighting_factor,
    max(cp.load_date) over (partition by cp.order_key) as load_date
from current_promotions as cp
inner join {{ ref('sales_order') }} as o on o.order_key = cp.order_key and o.is_current
inner join {{ ref('promotion') }} as p on p.promotion_key = cp.promotion_key

union all by name

select
    -1 as promotion_group_key,
    -1 as promotion_key,
    -1 as promotion_id,
    1.0 as weighting_factor,
    null as load_date
