-- Bridge over order lines: the link path every sales question walks (line to order to
-- store, member and cashier), resolved once into hash keys. Guest orders get the zero key
-- for the member. Insert-only: a line enters the bridge once its order's links exist.
with lines as (
    select order_line_hk, order_hk, product_hk, line_no, load_date
    from {{ ref('link_order_line') }}
    {%- if is_incremental() %}
    where order_line_hk not in (select order_line_hk from {{ this }})
    {%- endif %}
)

select
    l.order_line_hk,
    l.order_hk,
    l.product_hk,
    l.line_no,
    os.store_hk,
    coalesce(oc.customer_hk, {{ dv_zero_key() }}) as customer_hk,
    oe.employee_hk,
    greatest(l.load_date, os.load_date, oe.load_date) as load_date
from lines as l
inner join {{ ref('link_order_store') }} as os on os.order_hk = l.order_hk
inner join {{ ref('link_order_employee') }} as oe on oe.order_hk = l.order_hk
left join {{ ref('link_order_customer') }} as oc on oc.order_hk = l.order_hk
