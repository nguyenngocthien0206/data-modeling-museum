-- c01 reference answer, straight from the raw landing.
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
    select o.order_id, o.store_id, o.ordered_at, g.amount - coalesce(d.amount, 0) as net
    from orders as o
    inner join gross as g on g.order_id = o.order_id
    left join discount as d on d.order_id = o.order_id
    where o.status = 'completed'
),

store_versions as (
    select
        store_id,
        ward_code,
        updated_at as valid_from,
        lead(updated_at) over (partition by store_id order by updated_at, _load_date) as valid_to
    from landing_store
),

order_ward as (
    select n.net, v.ward_code
    from order_net as n
    inner join store_versions as v
        on v.store_id = n.store_id
        and n.ordered_at >= v.valid_from
        and (v.valid_to is null or n.ordered_at < v.valid_to)
),

wards as (
    select *
    from landing_ward
    qualify row_number() over (partition by ward_code order by _load_date desc) = 1
),

districts as (
    select *
    from landing_district
    qualify row_number() over (partition by district_code order by _load_date desc) = 1
),

provinces as (
    select *
    from landing_province
    qualify row_number() over (partition by province_code order by _load_date desc) = 1
),

mapping as (
    select *
    from landing_admin_unit_mapping
    qualify row_number() over (partition by old_ward_code order by _load_date desc) = 1
),

old_province_of_ward as (
    select w.ward_code, d.province_code
    from wards as w
    inner join districts as d on d.district_code = w.district_code
    union all
    select m.new_ward_code as ward_code, any_value(d.province_code) as province_code
    from mapping as m
    inner join wards as w on w.ward_code = m.old_ward_code
    inner join districts as d on d.district_code = w.district_code
    group by m.new_ward_code
)

select
    p.province_code,
    p.province_name,
    cast(sum(o.net) as bigint) as net_revenue
from order_ward as o
inner join old_province_of_ward as op on op.ward_code = o.ward_code
inner join provinces as p on p.province_code = op.province_code
group by p.province_code, p.province_name
order by p.province_code
