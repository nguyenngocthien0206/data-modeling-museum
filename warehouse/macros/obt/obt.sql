{#- OBT model helpers. They count toward the OBT model's code (design 9.5). -#}

{% macro obt_far_future() -%}
    timestamp '9999-12-31 00:00:00'
{%- endmacro %}

{% macro obt_history(versions, key, tracked) -%}
    {#-
        Version history of one entity for the tracked attributes: a landed version starts a
        new row only when one of them changed. A row is valid from the business time of the
        change (updated_at) until the next row starts. load_date is the extract of that
        version; key_load_date is the newest extract seen for the key, which tells the wide
        tables which entities changed since their last run.
    -#}
    select
        * exclude (_load_date, _state, _previous_state, _key_load_date),
        updated_at as valid_from,
        coalesce(lead(updated_at) over history, {{ obt_far_future() }}) as valid_to,
        lead(updated_at) over history is null as is_current,
        _load_date as load_date,
        _key_load_date as key_load_date
    from (
        select
            *,
            row({{ tracked | join(', ') }}) as _state,
            lag(row({{ tracked | join(', ') }})) over (
                partition by {{ key }} order by updated_at, _load_date
            ) as _previous_state,
            max(_load_date) over (partition by {{ key }}) as _key_load_date
        from {{ versions }}
    )
    where _previous_state is null or _previous_state is distinct from _state
    window history as (partition by {{ key }} order by updated_at, _load_date)
{%- endmacro %}

{% test obt_valid_intervals(model, key) %}
    {#- Versions of a key follow each other without overlap or gap; exactly one is current. -#}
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

{% test obt_unique_key(model, columns) %}
    {#- Fails for every combination of the columns that appears more than once. -#}
    select {{ columns | join(', ') }}, count(*) as rows_per_key
    from {{ model }}
    group by {{ columns | join(', ') }}
    having count(*) > 1
{% endtest %}
