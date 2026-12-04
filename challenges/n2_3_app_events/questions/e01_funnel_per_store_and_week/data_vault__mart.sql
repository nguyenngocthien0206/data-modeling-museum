-- e01 on the Data Vault information mart: the same star shape as Kimball, so this SQL is
-- the same as the Kimball answer. Notes from the Kimball file:
-- e01 on the Kimball star: the session fact holds the funnel steps of each session; an order
-- counts when the sales fact has it as completed (drill across on the order id).
with completed as (
    select distinct order_id from fct_sales_line where order_status = 'completed'
)

select
    s.store_id,
    d.week_start,
    count(*) as sessions,
    count(*) filter (where s.views > 0) as viewed,
    count(*) filter (where s.adds > 0) as added,
    count(*) filter (where s.checkouts > 0) as checked_out,
    count(c.order_id) as ordered,
    count(c.order_id) / count(*) as conversion_rate
from fct_app_session as s
inner join dim_date as d on d.date_key = s.date_key
left join completed as c on c.order_id = s.order_id
group by s.store_id, d.week_start
