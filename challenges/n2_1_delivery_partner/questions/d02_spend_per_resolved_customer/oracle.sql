-- d02 reference answer, straight from the raw landing.
with pos_orders as (
    select *
    from landing_sales_order
    qualify row_number() over (
        partition by order_id order by _load_date desc, updated_at desc
    ) = 1
),

pos_lines as (
    select *
    from landing_order_line
    qualify row_number() over (
        partition by order_id, line_no order by _load_date desc, updated_at desc
    ) = 1
),

pos_promotions as (
    select *
    from landing_order_promotion
    qualify row_number() over (
        partition by order_id, promotion_id order by _load_date desc, updated_at desc
    ) = 1
),

pos_net as (
    select
        o.order_id,
        o.customer_id,
        o.channel_code,
        o.ordered_at,
        g.amount - coalesce(d.amount, 0) as net
    from pos_orders as o
    inner join (
        select order_id, sum(line_amount) as amount from pos_lines group by order_id
    ) as g on g.order_id = o.order_id
    left join (
        select order_id, sum(discount_amount) as amount from pos_promotions group by order_id
    ) as d on d.order_id = o.order_id
    where o.status = 'completed'
),

partner_orders as (
    select *
    from landing_partner_order
    qualify row_number() over (
        partition by partner_order_id order by _load_date desc, updated_at desc
    ) = 1
),

partner_lines as (
    select *
    from landing_partner_order_line
    qualify row_number() over (
        partition by partner_order_id, line_no order by _load_date desc, updated_at desc
    ) = 1
),

partner_net as (
    select o.partner_order_id, o.partner_customer_id, o.ordered_at, sum(l.line_amount) as net
    from partner_orders as o
    inner join partner_lines as l on l.partner_order_id = o.partner_order_id
    where o.status = 'completed'
    group by o.partner_order_id, o.partner_customer_id, o.ordered_at
),

members as (
    select
        customer_id,
        full_name,
        case
            when regexp_replace(phone, '[^0-9]', '', 'g') like '84%'
                and length(regexp_replace(phone, '[^0-9]', '', 'g')) = 11
            then '0' || substr(regexp_replace(phone, '[^0-9]', '', 'g'), 3)
            else regexp_replace(phone, '[^0-9]', '', 'g')
        end as phone_key
    from landing_customer
    qualify row_number() over (
        partition by customer_id order by _load_date desc, updated_at desc
    ) = 1
),

partner_customers as (
    select
        partner_customer_id,
        full_name,
        case
            when regexp_replace(phone, '[^0-9]', '', 'g') like '84%'
                and length(regexp_replace(phone, '[^0-9]', '', 'g')) = 11
            then '0' || substr(regexp_replace(phone, '[^0-9]', '', 'g'), 3)
            else regexp_replace(phone, '[^0-9]', '', 'g')
        end as phone_key
    from landing_partner_customer
    qualify row_number() over (
        partition by partner_customer_id order by _load_date desc, updated_at desc
    ) = 1
),

resolved as (
    -- Identity: the normalized phone. A partner customer with a member's phone is that member.
    select p.partner_customer_id, p.full_name as partner_name, m.customer_id, m.full_name as member_name
    from partner_customers as p
    left join members as m on m.phone_key = p.phone_key
),

spend as (
    select 'member-' || customer_id as customer_ref, net as pos_net, 0 as delivery_net
    from pos_net
    where customer_id is not null
    union all
    select
        case
            when r.customer_id is not null then 'member-' || r.customer_id
            else 'partner-' || r.partner_customer_id
        end as customer_ref,
        0 as pos_net,
        n.net as delivery_net
    from partner_net as n
    inner join resolved as r on r.partner_customer_id = n.partner_customer_id
),

names as (
    select 'member-' || customer_id as customer_ref, full_name from members
    union all
    select 'partner-' || partner_customer_id, partner_name from resolved where customer_id is null
)

select
    s.customer_ref,
    n.full_name,
    cast(sum(s.pos_net) as bigint) as pos_net,
    cast(sum(s.delivery_net) as bigint) as delivery_net,
    cast(sum(s.pos_net + s.delivery_net) as bigint) as total_net
from spend as s
inner join names as n on n.customer_ref = s.customer_ref
group by s.customer_ref, n.full_name
order by s.customer_ref
