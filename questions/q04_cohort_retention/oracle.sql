-- Q04 reference answer, straight from the raw landing (no staging, no model).
with orders as (
    select *
    from landing_sales_order
    qualify row_number() over (
        partition by order_id order by _load_date desc, updated_at desc
    ) = 1
),

member_months as (
    select distinct customer_id, cast(date_trunc('month', ordered_at) as date) as order_month
    from orders
    where status = 'completed' and customer_id is not null
),

cohorts as (
    select customer_id, min(order_month) as cohort_month
    from member_months
    group by customer_id
),

cohort_sizes as (
    select cohort_month, count(*) as cohort_size
    from cohorts
    group by cohort_month
),

last_month as (
    select max(order_month) as month from member_months
),

offsets as (
    select range as months_after from range(1, 7)
),

grid as (
    select s.cohort_month, o.months_after, s.cohort_size
    from cohort_sizes as s
    cross join offsets as o
    where s.cohort_month + to_months(o.months_after) <= (select month from last_month)
),

activity as (
    select
        c.cohort_month,
        datediff('month', c.cohort_month, m.order_month) as months_after,
        count(distinct m.customer_id) as active_members
    from cohorts as c
    inner join member_months as m on m.customer_id = c.customer_id
    group by c.cohort_month, months_after
)

select
    g.cohort_month,
    g.months_after,
    g.cohort_size,
    coalesce(a.active_members, 0) as active_members,
    coalesce(a.active_members, 0) / g.cohort_size as retention
from grid as g
left join activity as a
    on a.cohort_month = g.cohort_month and a.months_after = g.months_after
order by g.cohort_month, g.months_after
