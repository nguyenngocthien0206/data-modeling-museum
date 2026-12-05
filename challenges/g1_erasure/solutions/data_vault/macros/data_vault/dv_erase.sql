{% macro dv_erase_personal_data() %}
    {#-
        Erasure in the personal data satellite (`dbt run-operation dv_erase_personal_data`).
        The satellite is insert-only, so the ordinary load only adds the blanked version;
        every older row still holds the member's data. This is the one place where the vault
        changes rows in place: the older rows are blanked and get the hash diff of the
        blanked version, because a hash of a phone number can be guessed back.

        The rows are updated, not deleted. The customer PIT points to each of them, and the
        information mart joins through those pointers: deleting them would drop dimension
        versions and move the keys every fact points to.
    -#}
    {% set sql %}
        update {{ ref('sat_customer_pii') }} as s
        set full_name = null,
            phone = null,
            email = null,
            date_of_birth = null,
            gender = null,
            address_line = null,
            hash_diff = blanked.hash_diff
        from (
            select customer_hk, hash_diff
            from {{ ref('sat_customer_pii') }}
            where customer_hk in (
                select {{ dv_hash(['customer_id']) }} from {{ ref('stg_erasure_request') }}
            )
            qualify row_number() over (partition by customer_hk order by load_date desc) = 1
        ) as blanked
        where s.customer_hk = blanked.customer_hk
          and (
              s.full_name is not null or s.phone is not null or s.email is not null
              or s.date_of_birth is not null or s.gender is not null
              or s.address_line is not null
          )
    {% endset %}
    {% do run_query(sql) %}
{% endmacro %}
