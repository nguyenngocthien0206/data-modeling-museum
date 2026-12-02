-- Hub: every ward business key from every source that carries it.
{{ dv_hub('ward_hk', ['ward_code'], [{'model': 'stg_ward__versions', 'columns': ['ward_code']}, {'model': 'stg_customer__versions', 'columns': ['ward_code']}, {'model': 'stg_store__versions', 'columns': ['ward_code']}]) }}
