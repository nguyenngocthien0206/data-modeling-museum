"""Personal data verification for governance challenges (design 10.3).

A challenge whose `data.py` defines `personal_values` names the values that must be gone
from a model after its procedure. The runner scans every string column of every table in
the model's DuckDB file for them before the procedure and after each step. The scan is
logical: it reads tables, not the bytes of the file.
"""

from __future__ import annotations

from pathlib import Path

import duckdb


def scan(database: Path, values: list[str]) -> dict[str, int]:
    """Rows holding one of `values`, per `table.column`; only columns with a hit are listed."""
    found = {}
    if not values:
        return found
    with duckdb.connect() as con:
        con.execute(f"attach '{database.as_posix()}' as model (read_only)")
        con.execute("create temp table personal as select unnest(?::varchar[]) as value", [values])
        columns = con.execute(
            """select c.schema_name, c.table_name, c.column_name
               from duckdb_columns() as c
               inner join duckdb_tables() as t
                   on t.database_name = c.database_name
                   and t.schema_name = c.schema_name
                   and t.table_name = c.table_name
               where c.database_name = 'model' and c.data_type = 'VARCHAR'
               order by all"""
        ).fetchall()
        for schema, table, column in columns:
            hits = con.execute(
                f'select count(*) from model."{schema}"."{table}" '
                f'where "{column}" in (select value from temp.personal)'
            ).fetchone()[0]
            if hits:
                found[f"{table}.{column}"] = hits
    return found
