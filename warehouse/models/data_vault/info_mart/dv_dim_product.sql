-- Products, type 2, from the product PIT: a version per change of the descriptive
-- satellite or the price satellite, starting at the business time of that change.
{{ config(alias='dim_product') }}

with versions as (
    select
        p.product_hk,
        p.snapshot_date,
        d.sku,
        d.product_name,
        d.category_id,
        d.size,
        d.is_active,
        pr.list_price,
        row_number() over (partition by p.product_hk order by p.snapshot_date) as version_number,
        greatest(d.updated_at, pr.updated_at) as changed_at
    from {{ ref('pit_product') }} as p
    inner join {{ ref('sat_product') }} as d
        on d.product_hk = p.product_hk and d.load_date = p.product_load_date
    inner join {{ ref('sat_product_price') }} as pr
        on pr.product_hk = p.price_hk and pr.load_date = p.price_load_date
)

select
    h.product_id * 1000 + v.version_number as product_key,
    h.product_id,
    v.sku,
    v.product_name,
    v.category_id,
    c.category_name,
    coalesce(v.size, 'n/a') as size,
    v.list_price,
    v.is_active,
    case
        when v.version_number = 1 then timestamp '1900-01-01 00:00:00' else v.changed_at
    end as valid_from,
    coalesce(
        lead(v.changed_at) over (partition by v.product_hk order by v.snapshot_date),
        timestamp '9999-12-31 00:00:00'
    ) as valid_to,
    lead(v.changed_at) over (partition by v.product_hk order by v.snapshot_date) is null
        as is_current,
    v.version_number
from versions as v
inner join {{ ref('hub_product') }} as h on h.product_hk = v.product_hk
left join {{ ref('ref_product_category') }} as c on c.category_id = v.category_id
