-- H03 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- H03 on the Kimball star. The many-to-many path between members and stores runs
-- through the sales fact; distinct stores per member and quarter come from it. The home province at the end of the quarter is on the customer version in
-- effect then, found through the durable customer id and the version dates. Guests are
-- the unknown member row (-1).
with member_quarter as (
    select f.customer_id, d.quarter_start, count(distinct f.store_id) as stores
    from fct_sales_line as f
    inner join dim_date as d on d.date_key = f.date_key
    where f.order_status = 'completed' and f.customer_id <> -1
    group by f.customer_id, d.quarter_start
),

home as (
    select m.quarter_start, m.stores, c.province_code, c.province_name
    from member_quarter as m
    inner join dim_customer as c
        on c.customer_id = m.customer_id
        and c.valid_from < m.quarter_start + interval 3 month
        and c.valid_to >= m.quarter_start + interval 3 month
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
