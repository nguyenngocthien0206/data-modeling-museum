{#- 3NF (Inmon EDW) helpers. They count toward the 3NF model's code (design 9.5). -#}

{% macro edw_key(entity, column) -%}
    {#-
        Warehouse key: 63 bits of the MD5 of the entity name and its source key. It does not
        depend on the source's key type or format, and a full refresh and an incremental run
        always give the same key without a key-map lookup. A null source key gives null.
    -#}
    cast(md5_number('{{ entity }}|' || cast({{ column }} as varchar)) >> 65 as bigint)
{%- endmacro %}

{% macro edw_far_future() -%}
    timestamp '9999-12-31 00:00:00'
{%- endmacro %}

{% macro edw_changed_keys(versions_models, key) -%}
    {#-
        Business keys with a version landed after the newest load already in this table.
        On a full refresh every key counts as changed.
    -#}
    {%- for model in versions_models %}
    select distinct {{ key }} from {{ ref(model) }}
    {%- if is_incremental() %}
    where _load_date > (select coalesce(max(load_date), date '1900-01-01') from {{ this }})
    {%- endif %}
    {%- if not loop.last %} union{% endif %}
    {%- endfor %}
{%- endmacro %}

{% macro edw_history(versions, key, tracked) -%}
    {#-
        Effective-dated records for the tracked attributes of one entity. A landed version
        starts a new record only when one of the tracked attributes changed. A record is
        effective from the business time of the change (updated_at) until the next record
        starts; the open record ends at the far future and is flagged current. load_date is
        the extract that brought the change (lineage).
    -#}
    {%- set state -%}
        md5(concat_ws('|', {% for c in tracked %}coalesce(cast({{ c }} as varchar), '<null>'){% if not loop.last %}, {% endif %}{% endfor %}))
    {%- endset %}
    select
        {{ key }},
        {% for c in tracked %}{{ c }},
        {% endfor -%}
        updated_at as eff_from,
        coalesce(lead(updated_at) over history, {{ edw_far_future() }}) as eff_to,
        lead(updated_at) over history is null as is_current,
        _load_date as load_date
    from (
        select
            *,
            {{ state }} as _state,
            lag({{ state }}) over (partition by {{ key }} order by updated_at, _load_date) as _previous_state
        from {{ versions }}
    )
    where _previous_state is null or _previous_state <> _state
    window history as (partition by {{ key }} order by updated_at, _load_date)
{%- endmacro %}

{% macro edw_versions(versions, keys) -%}
    {#-
        Every landed version of a transaction, never overwritten. The newest version of each
        key is flagged current; an older one records when its successor changed it.
    -#}
    select
        *,
        row_number() over newest_first = 1 as is_current,
        lag(updated_at) over newest_first as superseded_at
    from {{ versions }}
    window newest_first as (partition by {{ keys | join(', ') }} order by _load_date desc, updated_at desc)
{%- endmacro %}

{% test edw_history_intervals(model, key, from_column='eff_from', to_column='eff_to') %}
    {#-
        Fails for keys whose records overlap or leave a gap, or that have not exactly one
        current record. Also used on the mart's type 2 dimensions (valid_from, valid_to).
    -#}
    with ordered as (
        select
            {{ key }},
            {{ to_column }} as record_to,
            is_current,
            lead({{ from_column }}) over (partition by {{ key }} order by {{ from_column }}) as next_from
        from {{ model }}
    )
    select {{ key }}
    from ordered
    group by {{ key }}
    having sum(case when next_from is not null and next_from <> record_to then 1 else 0 end) > 0
        or sum(case when is_current then 1 else 0 end) <> 1
{% endtest %}

{% test edw_one_current_version(model, columns) %}
    {#- Fails for every transaction key without exactly one current version. -#}
    select {{ columns | join(', ') }}
    from {{ model }}
    group by {{ columns | join(', ') }}
    having sum(case when is_current then 1 else 0 end) <> 1
{% endtest %}
