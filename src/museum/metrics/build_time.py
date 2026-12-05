"""Full build and daily incremental cost (design 9.3).

- Full: `dbt run --full-refresh` on the model's folder, staging timed as its own record.
- Incremental: a full build with `as_of_load_date` set `days` before the last extract,
  then one `dbt run` per following day. This is the real daily operating cost.

`dbt run`, not `dbt build`: tests are a quality gate, not part of the load. The DuckDB
adapter reports no row counts, so the rows a day changed are measured directly: the
model file is copied before the run, then every table is compared with its copy. A row
counts when it is new or different; rewriting a row with the same values does not.

The incremental runs come first and the full build last, so the model is left in its
normal state (all data, built from scratch) for the metrics that follow.
"""

from __future__ import annotations

import shutil
import tempfile
import time
from datetime import date, timedelta
from pathlib import Path

import duckdb

from museum.warehouse import PROJECT_DIR, Paths, run_dbt

INCREMENTAL_DAYS = 7


def last_load_date(landing: Path) -> date:
    days = {p.name.removeprefix("load_date=") for p in landing.glob("*/load_date=*") if p.is_dir()}
    if not days:
        raise FileNotFoundError(f"no extracts under {landing}")
    return date.fromisoformat(max(days))


def _select(model: str) -> list[str]:
    return ["--select", f"path:models/{model}"]


def _timed_run(
    command: list[str], paths: Paths, as_of: date | None, project_dir: Path = PROJECT_DIR
) -> tuple[dict, float]:
    start = time.perf_counter()
    results = run_dbt(command, paths, as_of, project_dir)
    return results, round(time.perf_counter() - start, 3)


def _record(model, kind, as_of, results, wall, rows_changed=None) -> dict:
    return {
        "model": model,
        "kind": kind,
        "as_of": as_of.isoformat() if as_of else None,
        "seconds": round(results.get("elapsed_time", wall), 3),
        "wall_seconds": wall,
        "nodes": len(results.get("results", [])),
        "rows_changed": rows_changed,
    }


def full_build(model: str, paths: Paths) -> dict:
    """Staging must already be built for all data."""
    built, wall = _timed_run(["run", *_select(model), "--full-refresh"], paths, None)
    return _record(model, "full", None, built, wall)


def _columns(con, database: str, schema: str, table: str) -> list[tuple]:
    return con.execute(
        """select column_name, data_type from duckdb_columns()
           where database_name = ? and schema_name = ? and table_name = ?
           order by column_index""",
        [database, schema, table],
    ).fetchall()


def rows_changed(before: Path, after: Path) -> int:
    """Rows in `after` that are not in `before` (new or different), over every table.

    A table whose columns changed (a challenge adds one) was rewritten in full, so all its
    rows count.
    """
    return sum(t["changed"] for t in table_changes(before, after, removed=False).values())


def table_changes(before: Path, after: Path, removed: bool = True) -> dict[str, dict]:
    """Per table of `after`: rows new or different (`changed`) and, with `removed`, rows of
    `before` that are gone or different (`removed`). Only tables with a change are listed.
    A table that is new or whose columns changed counts all its rows as changed, and all the
    old ones as removed.
    """
    found = {}
    with duckdb.connect() as con:
        con.execute(f"attach '{before.as_posix()}' as before (read_only)")
        con.execute(f"attach '{after.as_posix()}' as after (read_only)")
        tables = con.execute(
            """select schema_name, table_name from duckdb_tables()
               where database_name = 'after' order by all"""
        ).fetchall()
        existing = set(
            con.execute(
                "select schema_name, table_name from duckdb_tables() where database_name = 'before'"
            ).fetchall()
        )
        for schema, table in tables:
            name = f'"{schema}"."{table}"'
            existed = (schema, table) in existing
            same_shape = existed and _columns(con, "after", schema, table) == _columns(
                con, "before", schema, table
            )
            if same_shape:
                new = f"select count(*) from (from after.{name} except all from before.{name})"
                old = f"select count(*) from (from before.{name} except all from after.{name})"
            else:
                new = f"select count(*) from after.{name}"
                old = f"select count(*) from before.{name}" if existed else "select 0"
            counts = {"changed": con.execute(new).fetchone()[0]}
            if removed:
                counts["removed"] = con.execute(old).fetchone()[0]
            if any(counts.values()):
                found[table] = counts
    return found


def incremental(
    model: str, paths: Paths, days: int = INCREMENTAL_DAYS, project_dir: Path = PROJECT_DIR
) -> list[dict]:
    """`project_dir` lets a challenge replay its own overlaid project."""
    last = last_load_date(paths.landing)
    start = last - timedelta(days=days)
    run_dbt(["run", *_select("staging")], paths, start, project_dir)
    run_dbt(["run", *_select(model), "--full-refresh"], paths, start, project_dir)
    records = []
    database = paths.database(model)
    with tempfile.TemporaryDirectory() as scratch:
        before = Path(scratch) / database.name
        for offset in range(1, days + 1):
            day = start + timedelta(days=offset)
            run_dbt(["run", *_select("staging")], paths, day, project_dir)
            shutil.copyfile(database, before)
            results, wall = _timed_run(["run", *_select(model)], paths, day, project_dir)
            records.append(
                _record(model, "incremental", day, results, wall, rows_changed(before, database))
            )
    return records


def measure(models: list[str], paths: Paths, days: int = INCREMENTAL_DAYS) -> list[dict]:
    records = [record for model in models for record in incremental(model, paths, days)]
    staging, wall = _timed_run(["run", *_select("staging")], paths, None)
    records.append(_record("staging", "full", None, staging, wall))
    records.extend(full_build(model, paths) for model in models)
    return records
