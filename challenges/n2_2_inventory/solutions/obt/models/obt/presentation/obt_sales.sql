-- One wide table for the sales process, at order line grain (ADR-0004). Every attribute a
-- question needs sits on the row: as-was columns (`_at_order`, the version in effect at the
-- order time) next to as-is columns (`_current`, the newest version). The order discount is
-- allocated to lines (largest remainder), so line measures add up; the order's promotions
-- are a list on every line, and `is_order_first_line` marks one line per order for anything
-- order-level, such as unnesting promotions.
--
-- Incremental: an order is rewritten when the order, a line or its promotions change, and
-- also when the member, product, store or cashier it points to gets a new version, because
-- the as-is columns move (a tier change rewrites every line that member ever bought).
--
-- Since the stock system started, every line also carries its ingredient cost
-- (`cost_of_goods`), at the store's moving average cost at the moment of the sale. Any new
-- stock event (a receipt, a correction, a sale, a waste record, a count) can move the
-- averages after it, so it also rewrites every order of that store from that moment on.
{{ config(materialized='incremental', unique_key='order_id', incremental_strategy='delete+insert') }}

{%- set watermark -%}
    (select coalesce(max(load_date), date '1900-01-01') from {{ this }})
{%- endset %}

with changed as (
    select order_id from {{ ref('int_order_lines') }}
    {%- if is_incremental() %}
    where load_date > {{ watermark }}
    union
    select order_id from {{ ref('int_order_promotions') }} where load_date > {{ watermark }}
    union
    select order_id from {{ ref('int_order_lines') }}
    where customer_id in (
            select customer_id from {{ ref('int_customer_versions') }}
            where key_load_date > {{ watermark }}
        )
        or product_id in (
            select product_id from {{ ref('int_product_versions') }}
            where key_load_date > {{ watermark }}
        )
        or store_id in (
            select store_id from {{ ref('int_store_versions') }}
            where key_load_date > {{ watermark }}
        )
        or cashier_employee_id in (
            select employee_id from {{ ref('int_employee_versions') }}
            where key_load_date > {{ watermark }}
        )
    union
    select l.order_id
    from {{ ref('int_order_lines') }} as l
    inner join (
        select store_id, min(event_at) as since
        from {{ ref('int_stock_events') }}
        where load_date > {{ watermark }}
        group by store_id
    ) as moved on moved.store_id = l.store_id and l.ordered_at >= moved.since
    {%- endif %}
),

lines as (
    select
        l.*,
        coalesce(p.order_discount, 0) as order_discount,
        p.promotions,
        sum(l.line_amount) over (partition by l.order_id) as order_gross,
        greatest(l.load_date, coalesce(p.load_date, l.load_date)) as order_load_date
    from {{ ref('int_order_lines') }} as l
    left join {{ ref('int_order_promotions') }} as p on p.order_id = l.order_id
    where l.order_id in (select order_id from changed)
),

line_cost as (
    select e.order_id, e.line_no, sum(e.quantity * c.average_cost) as cost_of_goods
    from {{ ref('int_stock_events') }} as e
    inner join {{ ref('int_ingredient_costs') }} as c
        on c.store_id = e.store_id
        and c.ingredient_id = e.ingredient_id
        and e.event_at >= c.valid_from
        and e.event_at < c.valid_to
    where e.event_type = 'sale' and e.order_id in (select order_id from changed)
    group by e.order_id, e.line_no
),

allocated as (
    select
        *,
        (order_discount * line_amount) // order_gross
        + case
            when row_number() over (
                partition by order_id
                order by (order_discount * line_amount) % order_gross desc, line_no
            ) <= order_discount - sum((order_discount * line_amount) // order_gross)
                over (partition by order_id)
            then 1 else 0
        end as discount_amount
    from lines
)

select
    a.order_id,
    a.line_no,
    a.line_no = min(a.line_no) over (partition by a.order_id) as is_order_first_line,
    a.ordered_at,
    cast(a.ordered_at as date) as order_date,
    cast(date_trunc('week', a.ordered_at) as date) as order_week_start,
    cast(date_trunc('month', a.ordered_at) as date) as order_month_start,
    cast(date_trunc('quarter', a.ordered_at) as date) as order_quarter_start,
    a.status as order_status,
    a.channel_code,

    a.store_id,
    s_now.store_code,
    s_now.store_name,
    s_now.province_code as store_province_code,
    s_now.province_name as store_province_name,
    s_then.status as store_status_at_order,
    s_now.status as store_status_current,
    s_now.opened_on as store_opened_on,
    s_now.closed_on as store_closed_on_current,

    a.customer_id,
    c_then.tier_code as customer_tier_at_order,
    c_now.tier_code as customer_tier_current,
    c_then.ward_code as customer_ward_code_at_order,
    c_now.ward_code as customer_ward_code_current,
    c_then.province_code as customer_province_code_at_order,
    c_then.province_name as customer_province_name_at_order,
    c_now.province_code as customer_province_code_current,
    c_now.province_name as customer_province_name_current,
    c_now.joined_at as customer_joined_at,

    a.product_id,
    p_now.sku,
    p_now.product_name,
    p_now.category_name,
    p_now.size,
    p_then.list_price as list_price_at_order,
    p_then.valid_from as list_price_at_order_since,
    p_then.previous_list_price as list_price_at_order_replaced,
    p_now.list_price as list_price_current,

    a.cashier_employee_id,
    e_then.role as cashier_role_at_order,
    e_now.role as cashier_role_current,

    a.quantity,
    a.unit_price,
    a.line_amount as gross_amount,
    a.discount_amount,
    a.line_amount - a.discount_amount as net_amount,
    a.promotions as order_promotions,
    lc.cost_of_goods,

    greatest(
        a.order_load_date,
        coalesce(c_now.key_load_date, a.order_load_date),
        p_now.key_load_date,
        s_now.key_load_date,
        e_now.key_load_date
    ) as load_date
from allocated as a
left join line_cost as lc on lc.order_id = a.order_id and lc.line_no = a.line_no
left join {{ ref('int_customer_versions') }} as c_then
    on c_then.customer_id = a.customer_id
    and a.ordered_at >= c_then.valid_from and a.ordered_at < c_then.valid_to
left join {{ ref('int_customer_versions') }} as c_now
    on c_now.customer_id = a.customer_id and c_now.is_current
left join {{ ref('int_product_versions') }} as p_then
    on p_then.product_id = a.product_id
    and a.ordered_at >= p_then.valid_from and a.ordered_at < p_then.valid_to
left join {{ ref('int_product_versions') }} as p_now
    on p_now.product_id = a.product_id and p_now.is_current
left join {{ ref('int_store_versions') }} as s_then
    on s_then.store_id = a.store_id
    and a.ordered_at >= s_then.valid_from and a.ordered_at < s_then.valid_to
left join {{ ref('int_store_versions') }} as s_now
    on s_now.store_id = a.store_id and s_now.is_current
left join {{ ref('int_employee_versions') }} as e_then
    on e_then.employee_id = a.cashier_employee_id
    and a.ordered_at >= e_then.valid_from and a.ordered_at < e_then.valid_to
left join {{ ref('int_employee_versions') }} as e_now
    on e_now.employee_id = a.cashier_employee_id and e_now.is_current
