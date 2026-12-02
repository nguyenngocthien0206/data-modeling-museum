-- The list price of a product over time: the menu board at any moment.
{{ config(materialized='incremental', unique_key='product_key', incremental_strategy='delete+insert') }}

with changed as (
    {{ edw_changed_keys(['stg_product__versions'], 'product_id') }}
),

versions as (
    select *
    from {{ ref('stg_product__versions') }}
    where product_id in (select product_id from changed)
),

history as (
    {{ edw_history('versions', 'product_id', ['list_price']) }}
)

select
    {{ edw_key('product', 'product_id') }} as product_key,
    list_price,
    eff_from,
    eff_to,
    is_current,
    load_date
from history
