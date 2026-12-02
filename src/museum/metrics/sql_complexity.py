"""SQL complexity of every answer file, counted by sqlglot, never by hand (design 9.1).

The SQL is parsed with the DuckDB dialect and every count comes from the syntax tree.
Lines are counted on sqlglot's own pretty-printed output with comments dropped, so the
author's layout, keyword case and comments never change a number.
"""

from __future__ import annotations

from dataclasses import asdict, dataclass

import sqlglot
from sqlglot import exp

from museum.questions.runner import answers
from museum.questions.spec import discover


@dataclass(frozen=True)
class Complexity:
    lines: int
    joins: int
    ctes: int
    subqueries: int
    window_functions: int
    tables: int


def measure(sql: str) -> Complexity:
    tree = sqlglot.parse_one(sql, read="duckdb")
    pretty = tree.sql(dialect="duckdb", pretty=True, comments=False)
    ctes = list(tree.find_all(exp.CTE))
    cte_names = {cte.alias_or_name for cte in ctes}
    tables = set()
    for table in tree.find_all(exp.Table):
        # A table function such as range(1, 7) is a Table node without a plain name.
        if not isinstance(table.this, exp.Identifier):
            continue
        name = ".".join(part for part in (table.catalog, table.db, table.name) if part)
        if name not in cte_names:
            tables.add(name.lower())
    return Complexity(
        lines=len(pretty.splitlines()),
        joins=len(list(tree.find_all(exp.Join))),
        ctes=len(ctes),
        # A query nested in an expression or a FROM clause; a CTE body is not one.
        subqueries=len(list(tree.find_all(exp.Subquery))) + len(list(tree.find_all(exp.Exists))),
        window_functions=len(list(tree.find_all(exp.Window))),
        tables=len(tables),
    )


def measure_answers(models: list[str] | None = None) -> list[dict]:
    """One record per answer file of every question, for the given models (default all)."""
    records = []
    for question in discover():
        for answer in answers(question):
            if models and answer.model not in models:
                continue
            counts = measure(answer.path.read_text(encoding="utf-8"))
            records.append(
                {
                    "question": question.id,
                    "model": answer.model,
                    "layer": answer.layer,
                    "file": answer.path.name,
                    **asdict(counts),
                }
            )
    return records
