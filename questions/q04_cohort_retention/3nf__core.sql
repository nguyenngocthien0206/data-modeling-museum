-- Q04 on the 3NF core: cohorts by the member's warehouse key, from current completed orders.
with member_months as (
    select distinct
        customer_key,
        cast(date_trunc('month', ordered_at) as date) as order_month
    from sales_order
    where is_current and status = 'completed' and customer_key is not null
),

cohorts as (
    select customer_key, min(order_month) as cohort_month
    from member_months
    group by customer_key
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
        count(distinct m.customer_key) as active_members
    from cohorts as c
    inner join member_months as m on m.customer_key = c.customer_key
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
