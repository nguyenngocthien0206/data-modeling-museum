-- H03 reference answer, straight from the raw landing (no staging, no model).
with orders as (
    select *
    from landing_sales_order
    qualify row_number() over (
        partition by order_id order by _load_date desc, updated_at desc
    ) = 1
),

member_quarter as (
    select
        customer_id,
        cast(date_trunc('quarter', ordered_at) as date) as quarter_start,
        count(distinct store_id) as stores
    from orders
    where status = 'completed' and customer_id is not null
    group by customer_id, quarter_start
),

customer_versions as (
    select *
    from landing_customer
    qualify row_number() over (
        partition by customer_id, updated_at order by _load_date desc
    ) = 1
),

home_at_end as (
    select m.quarter_start, m.customer_id, m.stores, v.ward_code
    from member_quarter as m
    inner join customer_versions as v
        on v.customer_id = m.customer_id
        and v.updated_at < m.quarter_start + interval 3 month
    qualify row_number() over (
        partition by m.quarter_start, m.customer_id order by v.updated_at desc
    ) = 1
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
)

select
    h.quarter_start,
    wp.province_code,
    wp.province_name,
    count(*) as active_members,
    count(*) filter (where h.stores >= 2) as multi_store_members,
    count(*) filter (where h.stores >= 2) / count(*) as multi_store_share
from home_at_end as h
inner join ward_province as wp on wp.ward_code = h.ward_code
group by h.quarter_start, wp.province_code, wp.province_name
order by h.quarter_start, wp.province_code
