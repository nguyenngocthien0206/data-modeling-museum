-- Q03 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- Q03 on the Kimball star. Per promotion it is an impact report through the bridge (each
-- line joins each promotion of its group once); the discount of one promotion is the
-- weighted share of the allocated line discounts. The check row reads the fact alone.
select
    b.promotion_id,
    count(distinct f.order_id) as orders_applied,
    cast(round(sum(f.discount_amount * b.weighting_factor)) as bigint) as total_discount,
    sum(f.gross_amount) as gross_revenue,
    sum(f.net_amount) as net_revenue
from fct_sales_line as f
inner join bridge_promotion_group as b on b.promotion_group_key = f.promotion_group_key
where f.order_status = 'completed' and f.promotion_group_key <> -1
group by b.promotion_id

union all

select
    -1 as promotion_id,
    count(distinct order_id) as orders_applied,
    sum(discount_amount) as total_discount,
    sum(gross_amount) as gross_revenue,
    sum(net_amount) as net_revenue
from fct_sales_line
where order_status = 'completed' and promotion_group_key <> -1
