{#-
    Data Vault macro library: hashing and shared constants (ADR-0003). Framework code:
    counted apart from the model's own code (design 9.5).

    Hash key recipe (DV2 Ch. 11): cast to text, trim, upper case, empty or null replaced by
    '-1', parts joined with '||', MD5, upper-case hex. Hash diffs use the same recipe without
    the upper case, so a change in letter case still counts as a change.
-#}

{% macro dv_hash(columns) -%}
    upper(md5(concat_ws('||',
        {%- for c in columns %}
        coalesce(nullif(upper(trim(cast({{ c }} as varchar))), ''), '-1'){% if not loop.last %},{% endif %}
        {%- endfor %}
    )))
{%- endmacro %}

{% macro dv_hash_diff(columns) -%}
    upper(md5(concat_ws('||',
        {%- for c in columns %}
        coalesce(nullif(trim(cast({{ c }} as varchar)), ''), '-1'){% if not loop.last %},{% endif %}
        {%- endfor %}
    )))
{%- endmacro %}

{% macro dv_zero_key() -%}
    '00000000000000000000000000000000'
{%- endmacro %}

{% macro dv_ghost_date() -%}
    date '1900-01-01'
{%- endmacro %}

{% macro dv_watermark() -%}
    {#- The newest load date already in this table (incremental runs only). -#}
    (select coalesce(max(load_date), {{ dv_ghost_date() }}) from {{ this }})
{%- endmacro %}

{% macro dv_not_null(columns) -%}
    {% for c in columns %}{{ c }} is not null{% if not loop.last %} and {% endif %}{% endfor %}
{%- endmacro %}
