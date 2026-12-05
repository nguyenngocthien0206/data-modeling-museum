-- H03 on the 3NF core: distinct stores per member and quarter from the current orders,
-- the address record in effect at the end of the quarter, then up the geography.
with member_quarter as (
    select
        customer_key,
        cast(date_trunc('quarter', ordered_at) as date) as quarter_start,
        count(distinct store_key) as stores
    from sales_order
    where is_current and status = 'completed' and customer_key is not null
    group by customer_key, quarter_start
),

ward_province as (
    select w.ward_key, p.province_code, p.province_name
    from geo_ward as w
    inner join geo_district as d on d.district_key = w.district_key
    inner join geo_province as p on p.province_key = d.province_key
),

home as (
    select m.quarter_start, m.stores, wp.province_code, wp.province_name
    from member_quarter as m
    inner join customer_address_history as a
        on a.customer_key = m.customer_key
        and a.eff_from < m.quarter_start + interval 3 month
        and a.eff_to >= m.quarter_start + interval 3 month
    inner join ward_province as wp on wp.ward_key = a.ward_key
)

select
    quarter_start,
    province_code,
    province_name,
    count(*) as active_members,
    count(*) filter (where stores >= 2) as multi_store_members,
    count(*) filter (where stores >= 2) / count(*) as multi_store_share
from home
group by quarter_start, province_code, province_name
