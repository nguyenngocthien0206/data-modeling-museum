{#- Kimball model helpers. They count toward the Kimball model's code (design 9.5). -#}

{% macro kimball_far_future() -%}
    timestamp '9999-12-31 00:00:00'
{%- endmacro %}

{% macro kimball_changed_keys(versions_models, key) -%}
    {#-
        Keys with a version landed after the newest one already in this table. On a full
        refresh every key counts as changed.
    -#}
    {%- for model in versions_models %}
    select distinct {{ key }} from {{ ref(model) }}
    {%- if is_incremental() %}
    where _load_date > (select coalesce(max(_load_date), date '1900-01-01') from {{ this }})
    {%- endif %}
    {%- if not loop.last %} union{% endif %}
    {%- endfor %}
{%- endmacro %}

{% macro kimball_scd2(versions, key, tracked) -%}
    {#-
        Type 2 history from landed versions. A version only opens a new row when a
        tracked (type 2) attribute changed; other changes are type 1 and are applied to
        every row by the caller. valid_from is the business time of the change
        (updated_at), so late facts find the version that was in effect when they happened.

        _load_date on every row is the newest load seen for that key, including versions
        that only changed type 1 attributes, so the incremental watermark never skips them.
    -#}
    {%- set fingerprint -%}
        md5(concat_ws('|', {% for c in tracked %}coalesce(cast({{ c }} as varchar), '<null>'){% if not loop.last %}, {% endif %}{% endfor %}))
    {%- endset %}
    select
        * exclude (_load_date, _state, _previous_state, _key_loaded),
        _key_loaded as _load_date,
        row_number() over history as version_number,
        coalesce(lead(valid_from) over history, {{ kimball_far_future() }}) as valid_to,
        lead(valid_from) over history is null as is_current
    from (
        select *, updated_at as valid_from
        from (
            select
                *,
                {{ fingerprint }} as _state,
                lag({{ fingerprint }}) over (
                    partition by {{ key }} order by updated_at, _load_date
                ) as _previous_state,
                max(_load_date) over (partition by {{ key }}) as _key_loaded
            from {{ versions }}
        )
        where _previous_state is null or _previous_state <> _state
    )
    window history as (partition by {{ key }} order by valid_from)
{%- endmacro %}

{% macro kimball_surrogate_key(natural_key, version='version_number') -%}
    {#-
        Deterministic surrogate key: natural key times 1000 plus the version number, so a
        full refresh and an incremental run always assign the same key (see the checklist).
    -#}
    cast({{ natural_key }} as bigint) * 1000 + {{ version }}
{%- endmacro %}

{% test kimball_scd2_intervals(model, key) %}
    {#- Fails for keys whose versions overlap or that do not have exactly one current row. -#}
    with ordered as (
        select
            {{ key }},
            valid_from,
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
