-- Calendar date dimension, pre-filled for several years (the same conformed calendar a
-- Kimball star uses; it needs no source data).
{{ config(alias='dim_date') }}

with days as (
    select cast(range as date) as calendar_date
    from range(date '2019-01-01', date '2027-01-01', interval 1 day)
)

select
    cast(strftime(calendar_date, '%Y%m%d') as integer) as date_key,
    calendar_date,
    year(calendar_date) as calendar_year,
    quarter(calendar_date) as calendar_quarter,
    cast(date_trunc('quarter', calendar_date) as date) as quarter_start,
    month(calendar_date) as calendar_month,
    strftime(calendar_date, '%B') as month_name,
    cast(date_trunc('month', calendar_date) as date) as month_start,
    isoyear(calendar_date) as iso_year,
    week(calendar_date) as iso_week,
    cast(date_trunc('week', calendar_date) as date) as week_start,
    isodow(calendar_date) as iso_day_of_week,
    strftime(calendar_date, '%A') as day_name,
    isodow(calendar_date) >= 6 as is_weekend
from days
