-- H01 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- H01 on the Kimball star. The fact holds each line's gross and its whole-VND share of the
-- order discount (largest remainder). The question wants the share before rounding to
-- whole VND, so the order's discount and gross are summed back from its lines and spread
-- again, line by line.
with lines as (
    select
        product_key,
        date_key,
        gross_amount,
        sum(discount_amount) over (partition by order_id) as order_discount,
        sum(gross_amount) over (partition by order_id) as order_gross
    from fct_sales_line
    where order_status = 'completed'
)

select
    p.category_id,
    p.category_name,
    d.month_start,
    sum(l.gross_amount)
    - sum(cast(l.order_discount * l.gross_amount / l.order_gross as decimal(38, 6)))
        as net_revenue
from lines as l
inner join dim_product as p on p.product_key = l.product_key
inner join dim_date as d on d.date_key = l.date_key
group by p.category_id, p.category_name, d.month_start
