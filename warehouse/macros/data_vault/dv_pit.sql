{#- Data Vault macro library: point-in-time tables (ADR-0003). -#}

{% macro dv_pit(hub, hub_key, satellites) -%}
    {#-
        Change-day PIT: one row per hub key per load date on which any of its satellites
        received a row, pointing to the newest row of every satellite as of that date (its
        hash key and load date), or to the ghost row when a satellite has nothing yet. A
        full daily grid would hold the same pointers on every day in between; it is left
        out for size (see the checklist, DV21). Look-ups between change days take the
        latest snapshot at or before the date wanted.

        satellites: list of {'model': satellite, 'alias': column prefix, 'key': its column
        matching the hub key, 'pointer': its own hash key column, 'where': optional filter}.
    -#}
    with change_days as (
        {%- for s in satellites %}
        select {{ s['key'] }} as {{ hub_key }}, load_date as snapshot_date
        from {{ ref(s['model']) }}
        where {{ s['key'] }} <> {{ dv_zero_key() }}
        {%- if s.get('where') %}
          and {{ s['where'] }}
        {%- endif %}
        {%- if is_incremental() %}
          and load_date > (select coalesce(max(snapshot_date), {{ dv_ghost_date() }}) from {{ this }})
        {%- endif %}
        {% if not loop.last %}union{% endif %}
        {%- endfor %}
    )

    select
        d.{{ hub_key }},
        d.snapshot_date,
        {%- for s in satellites %}
        coalesce(s{{ loop.index }}.{{ s['pointer'] }}, {{ dv_zero_key() }}) as {{ s['alias'] }}_hk,
        coalesce(s{{ loop.index }}.load_date, {{ dv_ghost_date() }}) as {{ s['alias'] }}_load_date{% if not loop.last %},{% endif %}
        {%- endfor %}
    from change_days as d
    inner join {{ ref(hub) }} as h on h.{{ hub_key }} = d.{{ hub_key }}
    {%- for s in satellites %}
    asof left join (
        select {{ s['key'] }} as matched_key, {{ s['pointer'] }}, load_date
        from {{ ref(s['model']) }}
        {%- if s.get('where') %}
        where {{ s['where'] }}
        {%- endif %}
    ) as s{{ loop.index }}
        on s{{ loop.index }}.matched_key = d.{{ hub_key }} and d.snapshot_date >= s{{ loop.index }}.load_date
    {%- endfor %}
{%- endmacro %}

{% test dv_unique_key(model, columns) %}
    {#- Fails for every combination of the columns that appears more than once. -#}
    select {{ columns | join(', ') }}, count(*) as rows_per_key
    from {{ model }}
    group by {{ columns | join(', ') }}
    having count(*) > 1
{% endtest %}

{% test dv_valid_intervals(model, key) %}
    {#-
        For a type 2 dimension built from the vault: versions of a key follow each other
        without overlap or gap, and exactly one is current.
    -#}
    with ordered as (
        select
            {{ key }},
            valid_to,
            is_current,
            lead(valid_from) over (partition by {{ key }} order by valid_from) as next_from
        from {{ model }}
    )
    select {{ key }}
    from ordered
    group by {{ key }}
    having sum(case when next_from is not null and next_from <> valid_to then 1 else 0 end) > 0
        or sum(case when is_current then 1 else 0 end) <> 1
{% endtest %}
