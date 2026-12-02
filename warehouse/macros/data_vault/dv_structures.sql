{#-
    Data Vault macro library: hubs, links, satellites, effectivity satellites (ADR-0003).

    Every structure is insert-only. A model calls one macro and is materialized as
    incremental with the append strategy. A run reads the staged versions landed after the
    newest load date already in the table, so one code path covers the first load (all
    versions at once, oldest first) and every daily load. Running the same load twice
    inserts nothing.

    Sources are staging `__versions` models: one row per key per extract, with
    `_load_date` (when the data arrived) and `updated_at` (when it changed in the source).
-#}

{% macro dv_hub(hub_key, business_keys, sources) -%}
    {#-
        sources: list of {'model': staging model, 'columns': its business key columns, in
        the order of business_keys}. A business key enters the hub the first time any source
        delivers it; record_source names that source.
    -#}
    with staged as (
        {%- for s in sources %}
        select
            {{ dv_hash(s['columns']) }} as {{ hub_key }},
            {%- for c in s['columns'] %}
            {{ c }} as {{ business_keys[loop.index0] }},
            {%- endfor %}
            _load_date as load_date,
            '{{ s['model'] }}' as record_source
        from {{ ref(s['model']) }}
        where {{ dv_not_null(s['columns']) }}
        {%- if is_incremental() %}
          and _load_date > {{ dv_watermark() }}
        {%- endif %}
        {% if not loop.last %}union all{% endif %}
        {%- endfor %}
    )

    select *
    from staged
    {%- if is_incremental() %}
    where {{ hub_key }} not in (select {{ hub_key }} from {{ this }})
    {%- endif %}
    qualify row_number() over (
        partition by {{ hub_key }} order by load_date, record_source
    ) = 1
{%- endmacro %}

{% macro dv_link(link_key, hubs, source, dependent_child=[]) -%}
    {#-
        hubs: list of {'key': hub hash key name, 'columns': business key columns in source}.
        dependent_child: extra columns that are part of the relationship (a line number).
        The link key hashes every hub's business key and the dependent child, in order.
    -#}
    {%- set all_columns = [] -%}
    {%- for h in hubs %}{% for c in h['columns'] %}{% do all_columns.append(c) %}{% endfor %}{% endfor -%}
    {%- for c in dependent_child %}{% do all_columns.append(c) %}{% endfor -%}
    with staged as (
        select
            {{ dv_hash(all_columns) }} as {{ link_key }},
            {%- for h in hubs %}
            {{ dv_hash(h['columns']) }} as {{ h['key'] }},
            {%- endfor %}
            {%- for c in dependent_child %}
            {{ c }},
            {%- endfor %}
            _load_date as load_date,
            '{{ source }}' as record_source
        from {{ ref(source) }}
        where {{ dv_not_null(all_columns) }}
        {%- if is_incremental() %}
          and _load_date > {{ dv_watermark() }}
        {%- endif %}
    )

    select *
    from staged
    {%- if is_incremental() %}
    where {{ link_key }} not in (select {{ link_key }} from {{ this }})
    {%- endif %}
    qualify row_number() over (partition by {{ link_key }} order by load_date) = 1
{%- endmacro %}

{% macro dv_sat(parent_key, parent_columns, payload, source, carried=['updated_at']) -%}
    {#-
        A row is inserted only when the hash diff of the payload differs from the previous
        version of the same parent: the previous row in this batch, or else the newest row
        already in the satellite. `carried` columns are stored as delivered but not hashed
        (updated_at: a new extract of an unchanged row is not a change). One ghost row
        (zero key, load date 1900-01-01) lets PIT lookups use inner joins.
    -#}
    with batch as (
        select
            {{ dv_hash(parent_columns) }} as {{ parent_key }},
            {{ dv_hash_diff(payload) }} as hash_diff,
            {%- for c in payload %}
            {{ c }},
            {%- endfor %}
            {%- for c in carried %}
            {{ c }},
            {%- endfor %}
            _load_date as load_date,
            '{{ source }}' as record_source
        from {{ ref(source) }}
        where {{ dv_not_null(parent_columns) }}
        {%- if is_incremental() %}
          and _load_date > {{ dv_watermark() }}
        {%- endif %}
    ),

    ordered as (
        select
            *,
            lag(hash_diff) over (
                partition by {{ parent_key }} order by load_date, updated_at
            ) as previous_in_batch
        from batch
    )

    {%- if is_incremental() %},

    newest_stored as (
        select {{ parent_key }}, hash_diff
        from {{ this }}
        where {{ parent_key }} <> {{ dv_zero_key() }}
        qualify row_number() over (partition by {{ parent_key }} order by load_date desc) = 1
    )
    {%- endif %}

    select o.* exclude (previous_in_batch)
    from ordered as o
    {%- if is_incremental() %}
    left join newest_stored as s on s.{{ parent_key }} = o.{{ parent_key }}
    where coalesce(o.previous_in_batch, s.hash_diff) is distinct from o.hash_diff
    {%- else %}
    where o.previous_in_batch is distinct from o.hash_diff
    {%- endif %}

    union all by name

    select
        {{ dv_zero_key() }} as {{ parent_key }},
        {{ dv_zero_key() }} as hash_diff,
        {{ dv_ghost_date() }} as load_date,
        'SYSTEM' as record_source
    {%- if is_incremental() %}
    where not exists (select 1 from {{ this }} where {{ parent_key }} = {{ dv_zero_key() }})
    {%- endif %}
{%- endmacro %}

{% macro dv_eff_sat(link_key, driving, secondary, source) -%}
    {#-
        Effectivity satellite on a driving-key link (DV2 Ch. 5): for each driving key (the
        customer) only one relationship (its ward) is active at a time. When a new version
        points elsewhere, two rows are inserted with the same load date: the new
        relationship becomes active and the previous one inactive, both effective from the
        business time of the change. Nothing is updated; end dates are derived downstream.

        driving, secondary: {'key': hub hash key name, 'columns': business key columns}.
    -#}
    {%- set link_columns = driving['columns'] + secondary['columns'] -%}
    with batch as (
        select
            {{ dv_hash(link_columns) }} as {{ link_key }},
            {{ dv_hash(driving['columns']) }} as {{ driving['key'] }},
            updated_at as effective_from,
            _load_date as load_date
        from {{ ref(source) }}
        where {{ dv_not_null(link_columns) }}
        {%- if is_incremental() %}
          and _load_date > {{ dv_watermark() }}
        {%- endif %}
    ),

    ordered as (
        select
            *,
            lag({{ link_key }}) over (
                partition by {{ driving['key'] }} order by load_date, effective_from
            ) as previous_in_batch
        from batch
    )

    {%- if is_incremental() %},

    active_stored as (
        select {{ driving['key'] }}, {{ link_key }}
        from {{ this }}
        where is_active
        qualify row_number() over (
            partition by {{ driving['key'] }} order by load_date desc
        ) = 1
    )
    {%- endif %},

    changes as (
        select
            o.{{ link_key }},
            o.{{ driving['key'] }},
            {%- if is_incremental() %}
            coalesce(o.previous_in_batch, s.{{ link_key }}) as previous_link,
            {%- else %}
            o.previous_in_batch as previous_link,
            {%- endif %}
            o.effective_from,
            o.load_date
        from ordered as o
        {%- if is_incremental() %}
        left join active_stored as s on s.{{ driving['key'] }} = o.{{ driving['key'] }}
        {%- endif %}
    )

    select
        {{ link_key }},
        {{ driving['key'] }},
        true as is_active,
        effective_from,
        load_date,
        '{{ source }}' as record_source
    from changes
    where previous_link is distinct from {{ link_key }}

    union all

    select
        previous_link as {{ link_key }},
        {{ driving['key'] }},
        false as is_active,
        effective_from,
        load_date,
        '{{ source }}' as record_source
    from changes
    where previous_link is not null and previous_link <> {{ link_key }}
{%- endmacro %}
