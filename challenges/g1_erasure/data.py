"""G1 personal data erasure: twenty members ask to be forgotten (design 10.3).

The requests arrive on the last base day and are carried out overnight:
- the member system blanks their personal attributes (name, phone, email, birth date,
  gender, street line) and sends the anonymized row as a new version on 2025-07-01. The
  member keeps their id, tier, ward and orders, so every total stays the same;
- an `erasure_request` extract lists who asked, and when.

`personal_values` collects what must disappear from every model: the raw values in the
landing and the cleaned ones staging hands to the models. A value that also belongs to
someone who did not ask (two members with the same name) cannot be told apart, so it is
skipped and counted. Birth date and gender are blanked too, but they are not looked for:
a date or a letter says nothing on its own.

`purge` blanks the same attributes in every archived extract. It writes new files and
moves them into place, so the base landing linked into the workspace is never touched.
"""

from __future__ import annotations

import os
from datetime import date, datetime, timedelta
from pathlib import Path

import duckdb
import numpy as np
import pyarrow as pa
import pyarrow.compute as pc
import pyarrow.parquet as pq

from museum.challenges.extension import latest_rows, write_extract
from museum.generator.schemas import SCHEMAS

ERASED_ON = date(2025, 7, 1)  # load date of the anonymized versions and the requests
MEMBERS = 20
WITH_HISTORY = 10  # of them, members whose street line changed at least once
PERSONAL = ("full_name", "phone", "email", "date_of_birth", "gender", "address_line")
LOOKED_FOR = ("full_name", "phone", "email", "address_line")

REQUEST_SCHEMA = pa.schema(
    [
        pa.field("customer_id", pa.int64(), nullable=False),
        pa.field("requested_at", pa.timestamp("us"), nullable=False),
        pa.field("created_at", pa.timestamp("us"), nullable=False),
        pa.field("updated_at", pa.timestamp("us"), nullable=False),
    ]
)


def _anonymous_schema(schema: pa.Schema) -> pa.Schema:
    """The customer schema with the personal attributes nullable."""
    for name in PERSONAL:
        index = schema.get_field_index(name)
        if index >= 0:
            schema = schema.set(index, schema.field(index).with_nullable(True))
    return schema


def _pattern(landing: Path, table: str) -> str:
    return (landing / table / "*" / "*.parquet").as_posix()


def chosen_members(landing: Path, seed: int) -> list[int]:
    """Ten members whose street line has a history and ten others, by seed."""
    with duckdb.connect() as con:
        rows = con.execute(
            f"""select customer_id, count(distinct address_line) > 1
                from read_parquet('{_pattern(landing, "customer")}', hive_partitioning = false)
                group by customer_id
                order by customer_id"""
        ).fetchall()
    moved = np.array([c for c, has_history in rows if has_history], dtype=np.int64)
    stayed = np.array([c for c, has_history in rows if not has_history], dtype=np.int64)
    rng = np.random.default_rng(seed)
    picked = [
        *rng.choice(moved, WITH_HISTORY, replace=False),
        *rng.choice(stayed, MEMBERS - WITH_HISTORY, replace=False),
    ]
    return sorted(int(c) for c in picked)


def erased_members(landing: Path) -> list[int]:
    with duckdb.connect() as con:
        rows = con.execute(
            f"""select distinct customer_id
                from read_parquet('{_pattern(landing, "erasure_request")}',
                                  hive_partitioning = false)
                order by 1"""
        ).fetchall()
    return [r[0] for r in rows]


def extend(landing: Path, seed: int, scale: str) -> None:
    members = chosen_members(landing, seed)
    rng = np.random.default_rng(seed + 1)
    day_before = datetime.combine(ERASED_ON - timedelta(days=1), datetime.min.time())
    requested = sorted(
        day_before + timedelta(hours=8, minutes=int(m)) for m in rng.integers(0, 12 * 60, MEMBERS)
    )
    write_extract(
        landing,
        "erasure_request",
        ERASED_ON,
        REQUEST_SCHEMA,
        {
            "customer_id": members,
            "requested_at": requested,
            "created_at": requested,
            "updated_at": requested,
        },
        "erasure",
    )

    carried_out = datetime.combine(ERASED_ON, datetime.min.time()) + timedelta(hours=2)
    latest = [
        r for r in latest_rows(landing, "customer", "customer_id") if r["customer_id"] in members
    ]
    schema = _anonymous_schema(SCHEMAS["customer"])
    columns = {
        field.name: [
            None
            if field.name in PERSONAL
            else carried_out
            if field.name == "updated_at"
            else row[field.name]
            for row in latest
        ]
        for field in schema
    }
    write_extract(landing, "customer", ERASED_ON, schema, columns, "erasure")


def personal_values(landing: Path, staging: Path) -> tuple[list[str], int]:
    """The values to look for in the models, and how many were skipped as shared."""
    members = erased_members(landing)
    looked_for = ", ".join(LOOKED_FOR)
    with duckdb.connect() as con:
        con.execute(f"attach '{staging.as_posix()}' as staging (read_only)")
        con.execute(
            "create temp table erased as select unnest(?::bigint[]) as customer_id", [members]
        )
        con.execute(
            f"""create temp table candidate as
                select distinct value from (
                    unpivot (
                        select {looked_for}
                        from read_parquet('{_pattern(landing, "customer")}',
                                          hive_partitioning = false)
                        where customer_id in (select customer_id from temp.erased)
                        union all
                        select {looked_for}
                        from staging.main.stg_customer__versions
                        where customer_id in (select customer_id from temp.erased)
                    ) on {looked_for} into name attribute value value
                )
                where value is not null"""
        )
        # Every string the models could hold for someone else: any text column of any
        # staging view, except the erased members' own customer rows.
        sources = con.execute(
            """select v.view_name, c.column_name
               from duckdb_views() as v
               inner join duckdb_columns() as c
                   on c.database_name = v.database_name
                   and c.schema_name = v.schema_name
                   and c.table_name = v.view_name
               where v.database_name = 'staging' and c.data_type = 'VARCHAR'
               order by all"""
        ).fetchall()
        shared: set[str] = set()
        for view, column in sources:
            others = (
                " and customer_id not in (select customer_id from temp.erased)"
                if view.startswith("stg_customer")
                else ""
            )
            shared.update(
                r[0]
                for r in con.execute(
                    f"""select distinct "{column}" from staging.main."{view}"
                        where "{column}" in (select value from temp.candidate){others}"""
                ).fetchall()
            )
        candidate = {r[0] for r in con.execute("select value from temp.candidate").fetchall()}
    return sorted(candidate - shared), len(candidate & shared)


def purge(landing: Path) -> dict:
    """Blank the erased members' personal attributes in every archived customer extract."""
    members = pa.array(erased_members(landing), pa.int64())
    files, rows = 0, 0
    for path in sorted((landing / "customer").glob("*/*.parquet")):
        table = pq.read_table(path)
        hit = pc.is_in(table["customer_id"], value_set=members)
        personal = [name for name in PERSONAL if name in table.column_names]
        exposed = pc.and_(hit, _any_valid(table, personal))
        count = pc.sum(pc.cast(exposed, pa.int64())).as_py() or 0
        if not count:
            continue
        schema = _anonymous_schema(table.schema)
        table = table.cast(schema)
        for name in personal:
            index = table.column_names.index(name)
            blank = pa.nulls(len(table), table.schema.field(index).type)
            table = table.set_column(
                index, schema.field(index), pc.if_else(hit, blank, table[name])
            )
        fresh = path.with_suffix(".purged")
        pq.write_table(table, fresh, compression="zstd")
        os.replace(fresh, path)
        files += 1
        rows += count
    return {"files_rewritten": files, "rows_purged": rows}


def _any_valid(table: pa.Table, names: list[str]) -> pa.Array:
    result = pc.is_valid(table[names[0]])
    for name in names[1:]:
        result = pc.or_(result, pc.is_valid(table[name]))
    return result
