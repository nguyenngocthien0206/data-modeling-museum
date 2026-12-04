-- x01 reference answer, straight from the raw landing.
with products as (
    select *
    from landing_product
    qualify row_number() over (
        partition by product_id order by _load_date desc, updated_at desc
    ) = 1
)

select
    case
        when list_price < 40000 then 'low'
        when list_price < 60000 then 'mid'
        else 'high'
    end as price_band,
    count(*) as products
from products
group by price_band
