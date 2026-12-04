-- c03 on the Data Vault core: Q05's as-was half (the ward link active for the member at the
-- order time, then ward, district, province), restricted to orders before the merger.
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
    select b.order_hk, b.customer_hk, sum(li.line_amount) as gross
    from bridge_order_line as b
    inner join lines as li on li.order_line_hk = b.order_line_hk
    group by b.order_hk, b.customer_hk
),

order_discount as (
    select order_hk, sum(discount_amount) as discount
    from discounts
    group by order_hk
),

order_net as (
    select g.customer_hk, o.ordered_at, g.gross - coalesce(d.discount, 0) as net
    from orders as o
    inner join order_gross as g on g.order_hk = o.order_hk
    left join order_discount as d on d.order_hk = o.order_hk
    where o.status = 'completed'
      and o.ordered_at < timestamp '2025-07-01 00:00:00'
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
        lead(e.effective_from) over (partition by e.customer_hk order by e.load_date) as valid_to,
        row_number() over (partition by e.customer_hk order by e.load_date desc) = 1 as is_newest
    from eff_sat_customer_ward as e
    inner join link_customer_ward as l on l.customer_ward_hk = e.customer_ward_hk
    inner join ward_province as wp on wp.ward_hk = l.ward_hk
    where e.is_active
)

select
    coalesce(r.province_code, 'GUEST') as province_code,
    coalesce(r.province_name, 'Guest') as province_name,
    sum(n.net) as net_revenue
from order_net as n
left join residence as r
    on r.customer_hk = n.customer_hk
    and n.ordered_at >= r.valid_from
    and (r.valid_to is null or n.ordered_at < r.valid_to)
group by 1, 2
