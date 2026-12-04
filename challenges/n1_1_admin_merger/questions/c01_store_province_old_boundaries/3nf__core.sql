-- c01 on the 3NF core: the store's ward (the EDW keeps its current ward; the mapping
-- only merges, so the province before the merger is derivable from it), then the boundaries.
with gross as (
    select order_key, sum(line_amount) as amount
    from order_line
    where is_current
    group by order_key
),

discount as (
    select order_key, sum(discount_amount) as amount
    from order_promotion
    where is_current
    group by order_key
),

order_net as (
    select o.store_key, g.amount - coalesce(d.amount, 0) as net
    from sales_order as o
    inner join gross as g on g.order_key = o.order_key
    left join discount as d on d.order_key = o.order_key
    where o.is_current and o.status = 'completed'
),

ward_boundaries as (
    -- Old ward: old province through its district, new province through the mapping.
    select w.ward_key, d.province_key as pre_key, nw.province_key as post_key
    from geo_ward as w
    inner join geo_district as d on d.district_key = w.district_key
    left join admin_unit_mapping as m on m.old_ward_key = w.ward_key
    left join geo_ward as nw on nw.ward_key = m.new_ward_key
    union all
    -- New ward: new province directly, old province through any old ward mapped to it.
    select w.ward_key, any_value(d.province_key) as pre_key, any_value(w.province_key) as post_key
    from geo_ward as w
    inner join admin_unit_mapping as m on m.new_ward_key = w.ward_key
    inner join geo_ward as ow on ow.ward_key = m.old_ward_key
    inner join geo_district as d on d.district_key = ow.district_key
    group by w.ward_key
)

select p.province_code, p.province_name, sum(n.net) as net_revenue
from order_net as n
inner join store as s on s.store_key = n.store_key
inner join ward_boundaries as b on b.ward_key = s.ward_key
inner join geo_province as p on p.province_key = b.pre_key
group by p.province_code, p.province_name
