-- Multivalued promotion bridge. A promotion group is the set of promotions applied to one
-- order, with a weighting factor equal to each promotion's share of the order discount
-- (summing to 1). Because shares differ from order to order, nearly every promoted order
-- has its own group, so the group key is the order id. Group -1 is "no promotion".
{{ config(materialized='incremental', unique_key='promotion_group_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ kimball_changed_keys(['stg_order_promotion__versions'], 'order_id') }}
),

order_promotions as (
    select *
    from {{ ref('stg_order_promotion') }}
    where order_id in (select order_id from changed)
),

weighted as (
    select
        order_id as promotion_group_key,
        promotion_id,
        case
            when sum(discount_amount) over (partition by order_id) = 0
            then 1.0 / count(*) over (partition by order_id)
            else discount_amount * 1.0 / sum(discount_amount) over (partition by order_id)
        end as weighting_factor,
        max(_load_date) over (partition by order_id) as _load_date
    from order_promotions
)

select
    w.promotion_group_key,
    p.promotion_key,
    w.promotion_id,
    w.weighting_factor,
    w._load_date
from weighted as w
inner join {{ ref('dim_promotion') }} as p on p.promotion_id = w.promotion_id

union all by name

select
    -1 as promotion_group_key,
    -1 as promotion_key,
    -1 as promotion_id,
    1.0 as weighting_factor,
    null as _load_date
