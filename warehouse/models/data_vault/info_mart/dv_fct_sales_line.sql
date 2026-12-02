-- Sales at order line grain, from the order line bridge and the newest row of each
-- satellite (order, order line, order promotion). The order discount is allocated to lines
-- in proportion to their gross amount (largest remainder). Each row points to the dimension
-- versions in effect at the order time (as-was) and carries the durable source ids.
{{ config(
    alias='fct_sales_line',
    materialized='incremental',
    unique_key='order_id',
    incremental_strategy='delete+insert'
) }}
-- depends_on: {{ ref('link_order_line') }}

with changed as (
    select b.order_hk
    from {{ ref('bridge_order_line') }} as b
    {%- if is_incremental() %}
    where b.order_hk in (
        select order_hk from {{ ref('sat_order') }}
        where load_date > (select coalesce(max(load_date), date '1900-01-01') from {{ this }})
        union
        select l.order_hk
        from {{ ref('sat_order_line') }} as s
        inner join {{ ref('link_order_line') }} as l on l.order_line_hk = s.order_line_hk
        where s.load_date > (select coalesce(max(load_date), date '1900-01-01') from {{ this }})
        union
        select l.order_hk
        from {{ ref('sat_order_promotion') }} as s
        inner join {{ ref('link_order_promotion') }} as l
            on l.order_promotion_hk = s.order_promotion_hk
        where s.load_date > (select coalesce(max(load_date), date '1900-01-01') from {{ this }})
    )
    {%- endif %}
),

orders as (
    select order_hk, ordered_at, status, channel_code, load_date
    from {{ ref('sat_order') }}
    where order_hk in (select order_hk from changed)
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

line_values as (
    select order_line_hk, quantity, unit_price, line_amount, load_date
    from {{ ref('sat_order_line') }}
    qualify row_number() over (partition by order_line_hk order by load_date desc) = 1
),

order_discount as (
    select l.order_hk, s.discount_amount as discount, s.load_date
    from {{ ref('link_order_promotion') }} as l
    inner join {{ ref('sat_order_promotion') }} as s on s.order_promotion_hk = l.order_promotion_hk
    where l.order_hk in (select order_hk from changed)
    qualify row_number() over (partition by l.order_promotion_hk order by s.load_date desc) = 1
),

discount_per_order as (
    select order_hk, sum(discount) as discount, max(load_date) as load_date
    from order_discount
    group by order_hk
),

with_order as (
    select
        ho.order_id,
        b.line_no,
        hp.product_id,
        lv.quantity,
        lv.unit_price,
        lv.line_amount as gross_amount,
        hs.store_id,
        hc.customer_id,
        he.employee_id,
        o.channel_code,
        o.ordered_at,
        o.status,
        coalesce(d.discount, 0) as order_discount,
        sum(lv.line_amount) over (partition by b.order_hk) as order_gross,
        d.order_hk is not null as has_promotion,
        greatest(
            o.load_date,
            max(lv.load_date) over (partition by b.order_hk),
            coalesce(d.load_date, o.load_date)
        ) as load_date
    from {{ ref('bridge_order_line') }} as b
    inner join orders as o on o.order_hk = b.order_hk
    inner join line_values as lv on lv.order_line_hk = b.order_line_hk
    inner join {{ ref('hub_order') }} as ho on ho.order_hk = b.order_hk
    inner join {{ ref('hub_product') }} as hp on hp.product_hk = b.product_hk
    inner join {{ ref('hub_store') }} as hs on hs.store_hk = b.store_hk
    inner join {{ ref('hub_employee') }} as he on he.employee_hk = b.employee_hk
    left join {{ ref('hub_customer') }} as hc on hc.customer_hk = b.customer_hk
    left join discount_per_order as d on d.order_hk = b.order_hk
),

allocated as (
    select
        *,
        (order_discount * gross_amount) // order_gross
        + case
            when row_number() over (
                partition by order_id
                order by (order_discount * gross_amount) % order_gross desc, line_no
            ) <= order_discount - sum((order_discount * gross_amount) // order_gross)
                over (partition by order_id)
            then 1 else 0
        end as discount_amount
    from with_order
)

select
    a.order_id,
    a.line_no,
    cast(strftime(a.ordered_at, '%Y%m%d') as integer) as date_key,
    a.ordered_at,
    s.store_key,
    coalesce(c.customer_key, -1) as customer_key,
    p.product_key,
    e.employee_key,
    ch.channel_key,
    case when a.has_promotion then a.order_id else -1 end as promotion_group_key,
    a.store_id,
    coalesce(a.customer_id, -1) as customer_id,
    a.product_id,
    a.employee_id,
    a.status as order_status,
    a.quantity,
    a.unit_price,
    a.gross_amount,
    a.discount_amount,
    a.gross_amount - a.discount_amount as net_amount,
    a.load_date
from allocated as a
asof left join {{ ref('dv_dim_store') }} as s
    on s.store_id = a.store_id and a.ordered_at >= s.valid_from
asof left join {{ ref('dv_dim_customer') }} as c
    on c.customer_id = a.customer_id and a.ordered_at >= c.valid_from
asof left join {{ ref('dv_dim_product') }} as p
    on p.product_id = a.product_id and a.ordered_at >= p.valid_from
asof left join {{ ref('dv_dim_employee') }} as e
    on e.employee_id = a.employee_id and a.ordered_at >= e.valid_from
inner join {{ ref('dv_dim_channel') }} as ch on ch.channel_code = a.channel_code
