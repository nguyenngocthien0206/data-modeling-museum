-- Promotions per order, newest version of each: one row per promoted order with the
-- promotions as a list and their total discount.
{{ config(materialized='incremental', unique_key='order_id', incremental_strategy='delete+insert') }}

with changed as (
    select order_id from {{ ref('stg_order_promotion__versions') }}
    {%- if is_incremental() %}
    where _load_date > (select max(load_date) from {{ this }})
    {%- endif %}
)

select
    op.order_id,
    list(
        {'promotion_id': op.promotion_id, 'promo_code': p.promo_code, 'discount_amount': op.discount_amount}
        order by op.promotion_id
    ) as promotions,
    sum(op.discount_amount) as order_discount,
    max(op._load_date) as load_date
from {{ ref('stg_order_promotion') }} as op
inner join {{ ref('stg_promotion') }} as p on p.promotion_id = op.promotion_id
where op.order_id in (select order_id from changed)
group by op.order_id
