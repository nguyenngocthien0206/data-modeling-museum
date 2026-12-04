"""Storage per model (design 9.4): compact size, tables and rows per layer.

A DuckDB file never shrinks: blocks freed by a dropped or replaced table stay in the file
until reused. The bench rebuilds every model several times, so the raw file size depends on
build history. The size reported is therefore that of a compact copy (every table copied
into a new file), which is what the model occupies after a fresh load. The raw file size and
its free blocks are kept next to it, apart, so fragmentation stays visible.

The compact size is exact to about one block (256 KiB), not to the byte: dbt builds tables
in parallel, so a rebuilt table can hold its rows in a slightly different order, compress to
a slightly different size and round to a different number of blocks. The copy itself runs on
one thread so it adds no noise of its own.

A table's layer is the folder under the model in dbt's node path (`core`, `mart`,
`raw_vault`, ...), read from the dbt manifest; a model with one layer has layer null.
"""

from __future__ import annotations

import json
import tempfile
from pathlib import Path

import duckdb

from museum.warehouse import DATABASES, Paths


def layers_from_manifest(paths: Paths, model: str) -> dict[str, str | None]:
    """Table name -> layer, for the model's nodes in the last dbt manifest."""
    manifest = paths.dbt_target / "manifest.json"
    if not manifest.exists():
        return {}
    nodes = json.loads(manifest.read_text(encoding="utf-8"))["nodes"].values()
    layers = {}
    for node in nodes:
        fqn = node.get("fqn", [])
        if node.get("resource_type") == "model" and len(fqn) > 2 and fqn[1] == model:
            layers[node.get("alias") or node["name"]] = fqn[2] if len(fqn) > 3 else None
    return layers


def compact_size(database: Path) -> int:
    """Bytes of a fresh file holding a copy of every table of `database`."""
    with tempfile.TemporaryDirectory() as scratch:
        copy = Path(scratch) / "compact.duckdb"
        with duckdb.connect() as con:
            con.execute("set threads = 1")
            con.execute(f"attach '{database.as_posix()}' as source (read_only)")
            con.execute(f"attach '{copy.as_posix()}' as compact")
            con.execute("copy from database source to compact")
            con.execute("checkpoint compact")
            con.execute("detach compact")
        return copy.stat().st_size


def tables_size(database: Path, tables: list[str]) -> dict:
    """Compact size and rows of some tables of `database` only, copied into a new file."""
    with tempfile.TemporaryDirectory() as scratch:
        copy = Path(scratch) / "tables.duckdb"
        with duckdb.connect() as con:
            con.execute("set threads = 1")
            con.execute(f"attach '{database.as_posix()}' as source (read_only)")
            con.execute(f"attach '{copy.as_posix()}' as compact")
            rows = {}
            for table in tables:
                con.execute(f'create table compact."{table}" as from source."{table}"')
                rows[table] = con.execute(f'select count(*) from compact."{table}"').fetchone()[0]
            con.execute("checkpoint compact")
            con.execute("detach compact")
        return {"compact_bytes": copy.stat().st_size, "rows": rows}


def measure(model: str, paths: Paths) -> dict:
    database = paths.database(model)
    if not database.exists():
        raise FileNotFoundError(f"{database} does not exist; run `museum build` first")
    with duckdb.connect(str(database)) as con:
        con.execute("checkpoint")
        block_size, used_blocks, free_blocks = con.execute(
            """select block_size, used_blocks, free_blocks from pragma_database_size()
               where database_name = ?""",
            [DATABASES[model]],
        ).fetchone()
        tables = con.execute(
            """select schema_name, table_name from duckdb_tables()
               where database_name = ? order by all""",
            [DATABASES[model]],
        ).fetchall()
        counts = {
            table: con.execute(f'select count(*) from "{schema}"."{table}"').fetchone()[0]
            for schema, table in tables
        }
    layer_of = layers_from_manifest(paths, model)
    layers: dict[str | None, dict] = {}
    for table, rows in counts.items():
        layer = layer_of.get(table)
        entry = layers.setdefault(layer, {"layer": layer, "tables": 0, "rows": 0})
        entry["tables"] += 1
        entry["rows"] += rows
    return {
        "model": model,
        "file_bytes": compact_size(database),
        "raw_file_bytes": database.stat().st_size,
        "block_size": block_size,
        "used_blocks": used_blocks,
        "free_blocks": free_blocks,
        "layers": sorted(layers.values(), key=lambda e: e["layer"] or ""),
    }
