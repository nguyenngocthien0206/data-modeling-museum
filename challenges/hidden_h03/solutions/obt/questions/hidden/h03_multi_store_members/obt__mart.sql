-- H03 on the wide tables: distinct stores per member and quarter from obt_sales, the
-- province from the obt_members version in effect at the end of the quarter.
with member_quarter as (
    select customer_id, order_quarter_start as quarter_start, count(distinct store_id) as stores
    from obt_sales
    where order_status = 'completed' and customer_id is not null
    group by customer_id, order_quarter_start
),

home as (
    select m.quarter_start, m.stores, v.province_code, v.province_name
    from member_quarter as m
    inner join obt_members as v
        on v.customer_id = m.customer_id
        and v.valid_from < m.quarter_start + interval 3 month
        and v.valid_to >= m.quarter_start + interval 3 month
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
