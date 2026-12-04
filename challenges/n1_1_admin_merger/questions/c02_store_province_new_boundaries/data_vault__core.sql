-- c02 on the Data Vault core: the store's ward at the order time from the effectivity
-- satellite, then the ward's province under the new boundaries through the mapping link.
with orders as (
    select order_hk, ordered_at, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

lines as (
    select order_line_hk, line_amount
    from sat_order_line
    qualify row_number() over (partition by order_line_hk order by load_date desc) = 1
),

discounts as (
    select l.order_hk, s.discount_amount
    from link_order_promotion as l
    inner join sat_order_promotion as s on s.order_promotion_hk = l.order_promotion_hk
    qualify row_number() over (partition by s.order_promotion_hk order by s.load_date desc) = 1
),

order_gross as (
    select b.order_hk, b.store_hk, sum(li.line_amount) as gross
    from bridge_order_line as b
    inner join lines as li on li.order_line_hk = b.order_line_hk
    group by b.order_hk, b.store_hk
),

order_discount as (
    select order_hk, sum(discount_amount) as discount
    from discounts
    group by order_hk
),

order_net as (
    select g.store_hk, o.ordered_at, g.gross - coalesce(d.discount, 0) as net
    from orders as o
    inner join order_gross as g on g.order_hk = o.order_hk
    left join order_discount as d on d.order_hk = o.order_hk
    where o.status = 'completed'
),

store_location as (
    -- The ward link active for the store at each moment, from the effectivity satellite.
    select
        e.store_hk,
        l.ward_hk,
        e.effective_from as valid_from,
        lead(e.effective_from) over (partition by e.store_hk order by e.load_date) as valid_to
    from eff_sat_store_ward as e
    inner join link_store_ward as l on l.store_ward_hk = e.store_ward_hk
    where e.is_active
),

wards as (
    select
        hw.ward_hk,
        coalesce(swp.province_code, d.province_code) as province_code,
        sw.district_code is not null as is_old_ward
    from hub_ward as hw
    inner join (
        select * from sat_ward
        qualify row_number() over (partition by ward_hk order by load_date desc) = 1
    ) as sw on sw.ward_hk = hw.ward_hk
    left join (
        select * from sat_ward_province
        qualify row_number() over (partition by ward_hk order by load_date desc) = 1
    ) as swp on swp.ward_hk = hw.ward_hk
    left join ref_district as d on d.district_code = sw.district_code
),

boundaries as (
    select w.ward_hk, w.province_code as pre_code, nw.province_code as post_code
    from wards as w
    left join link_ward_mapping as m on m.old_ward_hk = w.ward_hk
    left join wards as nw on nw.ward_hk = m.new_ward_hk
    where w.is_old_ward
    union all
    select w.ward_hk, any_value(ow.province_code) as pre_code, any_value(w.province_code) as post_code
    from wards as w
    inner join link_ward_mapping as m on m.new_ward_hk = w.ward_hk
    inner join wards as ow on ow.ward_hk = m.old_ward_hk
    where not w.is_old_ward
    group by w.ward_hk
)

select p.province_code, p.province_name, sum(n.net) as net_revenue
from order_net as n
inner join store_location as sl
    on sl.store_hk = n.store_hk
    and n.ordered_at >= sl.valid_from
    and (sl.valid_to is null or n.ordered_at < sl.valid_to)
inner join boundaries as b on b.ward_hk = sl.ward_hk
inner join ref_province as p on p.province_code = b.post_code
group by p.province_code, p.province_name
