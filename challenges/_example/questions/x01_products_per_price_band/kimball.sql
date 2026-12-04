-- x01 on the Kimball star: the new attribute on the current product rows.
select price_band, count(*) as products
from dim_product
where is_current
group by price_band
