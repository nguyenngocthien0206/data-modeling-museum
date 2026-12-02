-- Reference table: product category codes (static code list, not a hub; DV24).
{{ config(materialized='table') }}

select
    category_id,
    category_name,
    _load_date as load_date,
    'stg_product_category' as record_source
from {{ ref('stg_product_category') }}
