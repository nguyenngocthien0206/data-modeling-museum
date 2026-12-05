-- H03 on the Data Vault core. The bridge ties each order to its member and store, so
-- distinct stores per member and quarter come from it. The effectivity satellite says
-- which ward link was active and since when, as in Q05; the one in effect at the end of
-- the quarter gives the province.
with orders as (
    select order_hk, ordered_at, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

order_parties as (
    select distinct order_hk, customer_hk, store_hk
    from bridge_order_line
),

member_quarter as (
    select
        p.customer_hk,
        cast(date_trunc('quarter', o.ordered_at) as date) as quarter_start,
        count(distinct p.store_hk) as stores
    from orders as o
    inner join order_parties as p on p.order_hk = o.order_hk
    where o.status = 'completed'
    group by p.customer_hk, quarter_start
),

ward_province as (
    select hw.ward_hk, p.province_code, p.province_name
    from hub_ward as hw
    inner join sat_ward as sw on sw.ward_hk = hw.ward_hk
    inner join ref_district as d on d.district_code = sw.district_code
    inner join ref_province as p on p.province_code = d.province_code
    qualify row_number() over (partition by hw.ward_hk order by sw.load_date desc) = 1
),

residence as (
    select
        e.customer_hk,
        wp.province_code,
        wp.province_name,
        e.effective_from as valid_from,
        lead(e.effective_from) over (partition by e.customer_hk order by e.load_date) as valid_to
    from eff_sat_customer_ward as e
    inner join link_customer_ward as l on l.customer_ward_hk = e.customer_ward_hk
    inner join ward_province as wp on wp.ward_hk = l.ward_hk
    where e.is_active
),

home as (
    select m.quarter_start, m.stores, r.province_code, r.province_name
    from member_quarter as m
    inner join residence as r
        on r.customer_hk = m.customer_hk
        and r.valid_from < m.quarter_start + interval 3 month
        and (r.valid_to is null or r.valid_to >= m.quarter_start + interval 3 month)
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
