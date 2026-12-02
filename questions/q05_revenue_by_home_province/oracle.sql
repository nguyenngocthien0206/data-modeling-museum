-- Q05 reference answer, straight from the raw landing (no staging, no model).
with orders as (
    select *
    from landing_sales_order
    qualify row_number() over (
        partition by order_id order by _load_date desc, updated_at desc
    ) = 1
),

lines as (
    select *
    from landing_order_line
    qualify row_number() over (
        partition by order_id, line_no order by _load_date desc, updated_at desc
    ) = 1
),

promotions as (
    select *
    from landing_order_promotion
    qualify row_number() over (
        partition by order_id, promotion_id order by _load_date desc, updated_at desc
    ) = 1
),

gross as (
    select order_id, sum(line_amount) as amount
    from lines
    group by order_id
),

discount as (
    select order_id, sum(discount_amount) as amount
    from promotions
    group by order_id
),

order_net as (
    select o.customer_id, o.ordered_at, g.amount - coalesce(d.amount, 0) as net
    from orders as o
    inner join gross as g on g.order_id = o.order_id
    left join discount as d on d.order_id = o.order_id
    where o.status = 'completed'
),

ward_province as (
    select w.ward_code, p.province_code, p.province_name
    from (
        select * from landing_ward
        qualify row_number() over (partition by ward_code order by _load_date desc) = 1
    ) as w
    inner join (
        select * from landing_district
        qualify row_number() over (partition by district_code order by _load_date desc) = 1
    ) as d on d.district_code = w.district_code
    inner join (
        select * from landing_province
        qualify row_number() over (partition by province_code order by _load_date desc) = 1
    ) as p on p.province_code = d.province_code
),

customer_versions as (
    select
        customer_id,
        ward_code,
        updated_at as valid_from,
        lead(updated_at) over (partition by customer_id order by updated_at, _load_date) as valid_to,
        row_number() over (
            partition by customer_id order by updated_at desc, _load_date desc
        ) = 1 as is_latest
    from landing_customer
),

tagged as (
    select n.net, at_order.ward_code as ward_at_order, latest.ward_code as ward_current
    from order_net as n
    left join customer_versions as at_order
        on at_order.customer_id = n.customer_id
        and n.ordered_at >= at_order.valid_from
        and (at_order.valid_to is null or n.ordered_at < at_order.valid_to)
    left join customer_versions as latest
        on latest.customer_id = n.customer_id and latest.is_latest
),

by_perspective as (
    select 'at_order' as perspective, ward_at_order as ward_code, net from tagged
    union all
    select 'current' as perspective, ward_current as ward_code, net from tagged
)

select
    b.perspective,
    coalesce(wp.province_code, 'GUEST') as province_code,
    coalesce(wp.province_name, 'Guest') as province_name,
    cast(sum(b.net) as bigint) as net_revenue
from by_perspective as b
left join ward_province as wp on wp.ward_code = b.ward_code
group by b.perspective, province_code, province_name
order by b.perspective, province_code
