"""Storage per model (design 9.4): file size after CHECKPOINT, tables and rows per layer.

A table's layer is the folder under the model in dbt's node path (`core`, `mart`,
`raw_vault`, ...), read from the dbt manifest; a model with one layer has layer null.
"""

from __future__ import annotations

import json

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


def measure(model: str, paths: Paths) -> dict:
    database = paths.database(model)
    if not database.exists():
        raise FileNotFoundError(f"{database} does not exist; run `museum build` first")
    with duckdb.connect(str(database)) as con:
        con.execute("checkpoint")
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
    wal = database.with_name(database.name + ".wal")
    size = database.stat().st_size + (wal.stat().st_size if wal.exists() else 0)
    return {
        "model": model,
        "file_bytes": size,
        "layers": sorted(layers.values(), key=lambda e: e["layer"] or ""),
    }
