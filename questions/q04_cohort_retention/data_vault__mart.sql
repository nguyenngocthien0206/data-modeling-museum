-- Q04 on the Data Vault information mart. The mart is a star built from the PITs, the
-- bridge and the satellites, so this SQL is the same as the Kimball answer. Notes from the
-- Kimball file:
-- Q04 on the Kimball star: cohorts from the fact, by durable customer id (guests excluded).
with member_months as (
    select distinct f.customer_id, d.month_start as order_month
    from fct_sales_line as f
    inner join dim_date as d on d.date_key = f.date_key
    where f.order_status = 'completed' and f.customer_id <> -1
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

offsets as (
    select range as months_after from range(1, 7)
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
