-- Q04 on the Data Vault core: members come from the bridge (guests have the zero key),
-- order months from the newest order satellite row.
with orders as (
    select order_hk, ordered_at, status
    from sat_order
    qualify row_number() over (partition by order_hk order by load_date desc) = 1
),

member_months as (
    select distinct
        b.customer_hk,
        cast(date_trunc('month', o.ordered_at) as date) as order_month
    from bridge_order_line as b
    inner join orders as o on o.order_hk = b.order_hk
    where o.status = 'completed' and b.customer_hk <> '00000000000000000000000000000000'
),

cohorts as (
    select customer_hk, min(order_month) as cohort_month
    from member_months
    group by customer_hk
),

cohort_sizes as (
    select cohort_month, count(*) as cohort_size
    from cohorts
    group by cohort_month
),

offsets as (
    select range as months_after from range(1, 7)
),

activity as (
    select
        c.cohort_month,
        datediff('month', c.cohort_month, m.order_month) as months_after,
        count(distinct m.customer_hk) as active_members
    from cohorts as c
    inner join member_months as m on m.customer_hk = c.customer_hk
    group by c.cohort_month, months_after
)

select
    s.cohort_month,
    o.months_after,
    s.cohort_size,
    coalesce(a.active_members, 0) as active_members,
    coalesce(a.active_members, 0) / s.cohort_size as retention
from cohort_sizes as s
cross join offsets as o
left join activity as a
    on a.cohort_month = s.cohort_month and a.months_after = o.months_after
where s.cohort_month + to_months(o.months_after) <= (select max(order_month) from member_months)
