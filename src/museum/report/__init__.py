"""`museum report`: turn the results JSON into markdown tables and charts.

One markdown file per axis (correctness, consumption, production), and one for the hidden
questions. Every table shows one
measure; no number is ever combined with another into a total or a score (design 12.7).
"""

from __future__ import annotations

import statistics
from pathlib import Path

from museum.metrics.results import read_all

MODEL_ORDER = ("staging", "3nf", "kimball", "data_vault", "obt")
LAYER_ORDER = ("core", "mart", None)
COMPLEXITY_MEASURES = (
    ("joins", "Joins"),
    ("ctes", "CTEs"),
    ("subqueries", "Subqueries"),
    ("window_functions", "Window functions"),
    ("tables", "Distinct tables referenced"),
    ("lines", "Lines after formatting"),
)


def label(model: str, layer: str | None) -> str:
    return model if layer is None else f"{model} {layer}"


def _sort_key(model: str, layer: str | None = None) -> tuple:
    rank = MODEL_ORDER.index(model) if model in MODEL_ORDER else len(MODEL_ORDER)
    return rank, model, LAYER_ORDER.index(layer) if layer in LAYER_ORDER else 0


def answer_labels(records: list[dict]) -> list[tuple[str, str | None]]:
    pairs = {(r["model"], r["layer"]) for r in records}
    return sorted(pairs, key=lambda p: _sort_key(*p))


def table(header: list[str], rows: list[list]) -> str:
    def text(value) -> str:
        return "" if value is None else str(value)

    lines = ["| " + " | ".join(header) + " |", "|" + "|".join("---" for _ in header) + "|"]
    lines += ["| " + " | ".join(text(v) for v in row) + " |" for row in rows]
    return "\n".join(lines)


def _number(value: float, digits: int = 1) -> str:
    return f"{value:,.{digits}f}"


def _environment(document: dict) -> str:
    """Where the numbers come from, once at the top of each file."""
    env = document["environment"]
    machine = env["machine"]
    versions = ", ".join(f"{k} {v}" for k, v in env["versions"].items() if v)
    return "\n".join(
        [
            f"- Scale: `{document['scale']}`",
            f"- Machine: {machine['cpu']}, {machine['cores']} cores, {machine['ram_gb']} GB RAM, "
            f"{machine['os']}, Python {machine['python']}",
            f"- Versions: {versions}",
        ]
    )


def _run(document: dict) -> str:
    """When one metric was measured, and with which settings."""
    settings = document["environment"]["settings"]
    line = f"Measured {document['generated_at']}"
    if settings:
        line += "; " + ", ".join(f"{k} {v}" for k, v in settings.items())
    return f"_{line}._"


def _per_question(records: list[dict], cell) -> str:
    labels = answer_labels(records)
    by_key = {(r["question"], r["model"], r["layer"]): r for r in records}
    questions = sorted({r["question"] for r in records})
    rows = []
    for qid in questions:
        rows.append([qid, *[cell(by_key.get((qid, m, layer))) for m, layer in labels]])
    return table(["Question", *[label(m, layer) for m, layer in labels]], rows)


def correctness_md(documents: dict) -> str | None:
    document = documents.get("correctness")
    if not document:
        return None
    records = document["records"]
    parts = [
        "# Correctness",
        "Each model's answer compared with the reference answer computed from the raw "
        "landing. A model that fails a question gets no query time for it.",
        _environment(document),
        _per_question(records, lambda r: "" if r is None else ("pass" if r["ok"] else "FAIL")),
    ]
    failures = [r for r in records if not r["ok"]]
    for r in failures:
        problems = "; ".join(r["problems"]) or "no detail"
        parts.append(f"- {r['question']} {label(r['model'], r['layer'])}: {problems}")
    return "\n\n".join(parts) + "\n"


def consumption_md(documents: dict) -> str | None:
    complexity, timing = documents.get("complexity"), documents.get("query_time")
    if not complexity and not timing:
        return None
    parts = ["# Consumption", _environment(complexity or timing)]
    if complexity:
        parts += [
            "## SQL complexity",
            "Counted by sqlglot on each answer file, parsed with the DuckDB dialect. Lines "
            "are counted after sqlglot pretty-prints the query without comments, so the "
            "author's style does not matter. One table per measure.",
            _run(complexity),
        ]
        for key, title in COMPLEXITY_MEASURES:
            parts += [f"### {title}", _per_question(complexity["records"], _cell(key))]
        parts.append("![Joins per question](complexity_joins.png)")
    if timing:

        def time_cell(r):
            if r is None:
                return ""
            if r["status"] != "timed":
                return "not timed (wrong answer)"
            return f"{r['median_ms']:.1f} ({r['min_ms']:.1f} to {r['max_ms']:.1f})"

        parts += [
            "## Query time",
            "Median milliseconds, with min to max in brackets. Each model runs in its own "
            "process on its own file only, after one warm-up run.",
            _run(timing),
            _per_question(timing["records"], time_cell),
            "![Median query time per question](query_time.png)",
        ]
    return "\n\n".join(parts) + "\n"


def _cell(key: str):
    return lambda r: "" if r is None else r[key]


def production_md(documents: dict) -> str | None:
    build, store, code = (
        documents.get("build"),
        documents.get("storage"),
        documents.get("code_size"),
    )
    if not (build or store or code):
        return None
    parts = ["# Production", _environment(build or store or code)]
    if build:
        records = build["records"]
        full = sorted(
            (r for r in records if r["kind"] == "full"), key=lambda r: _sort_key(r["model"])
        )
        parts += [
            "## Build",
            "`dbt run`, without tests. Seconds are dbt's own elapsed time; wall seconds add "
            "Python start-up and dbt parsing.",
            _run(build),
            "### Full build",
            table(
                ["Model", "Seconds", "Wall seconds", "dbt nodes"],
                [
                    [
                        r["model"],
                        _number(r["seconds"], 2),
                        _number(r["wall_seconds"], 2),
                        r["nodes"],
                    ]
                    for r in full
                ],
            ),
        ]
        daily = {}
        for r in records:
            if r["kind"] == "incremental":
                daily.setdefault(r["model"], []).append(r)
        if daily:
            rows = []
            for model in sorted(daily, key=_sort_key):
                days = daily[model]
                seconds = [d["seconds"] for d in days]
                rows.append(
                    [
                        model,
                        len(days),
                        _number(statistics.median(seconds), 2),
                        _number(min(seconds), 2),
                        _number(max(seconds), 2),
                        f"{statistics.median(d['rows_changed'] for d in days):,.0f}",
                    ]
                )
            parts += [
                "### Daily incremental",
                "A full build up to a few days before the last extract, then one run per day. "
                "Rows changed are rows new or different after the day's run, over every table.",
                table(
                    ["Model", "Days", "Median seconds", "Min", "Max", "Median rows changed"], rows
                ),
            ]
        parts.append("![Full build and daily incremental time](build_time.png)")
    if store:
        rows = []
        for r in sorted(store["records"], key=lambda r: _sort_key(r["model"])):
            for layer in r["layers"]:
                rows.append(
                    [
                        r["model"],
                        layer["layer"] or "(one layer)",
                        layer["tables"],
                        f"{layer['rows']:,}",
                    ]
                )
        files = [
            [
                r["model"],
                _number(r["file_bytes"] / 2**20, 1),
                _number(r["raw_file_bytes"] / 2**20, 1),
                f"{r['free_blocks']:,} of {r['used_blocks'] + r['free_blocks']:,}",
            ]
            for r in sorted(store["records"], key=lambda r: _sort_key(r["model"]))
        ]
        parts += [
            "## Storage",
            "One DuckDB file per model holds all its layers. The size is that of a compact "
            "copy (every table copied into a new file), so it does not depend on how many "
            "times the model was rebuilt. The raw file and its free blocks, left behind by "
            "earlier builds, are shown apart for fragmentation.",
            _run(store),
            "### File size",
            table(["Model", "MiB (compact)", "Raw file MiB", "Free blocks"], files),
            "### Tables and rows per layer",
            table(["Model", "Layer", "Tables", "Rows"], rows),
            "![File size per model](storage.png)",
        ]
    if code:
        rows = [
            [
                r["model"],
                r["dbt_models"],
                r["files"],
                r["handwritten_sql"],
                r["handwritten_yaml"],
                r["handwritten_macros"],
                r["framework_lines"],
                "not compiled" if r["compiled_lines"] is None else r["compiled_lines"],
            ]
            for r in sorted(code["records"], key=lambda r: _sort_key(r["model"]))
        ]
        parts += [
            "## Code size",
            "Hand-written lines are non-blank, non-comment lines and approximate authoring "
            "effort. Framework lines are shared macro libraries for a model family. Compiled "
            "lines are what dbt actually runs, and what someone reads when debugging.",
            _run(code),
            table(
                [
                    "Model",
                    "dbt models",
                    "Files",
                    "SQL lines",
                    "YAML lines",
                    "Macro lines",
                    "Framework lines",
                    "Compiled lines",
                ],
                rows,
            ),
        ]
    return "\n\n".join(parts) + "\n"


def hidden_md(documents: dict) -> str | None:
    """The hidden questions (design 12.5), kept apart from the main ones."""
    document = documents.get("hidden")
    if not document:
        return None
    records = document["records"]

    def verdict(r):
        if r is None:
            return ""
        if r["answerable"]:
            return "pass" if r["ok"] else "FAIL"
        return f"change: {r['overlay']}" if r["overlay"] else "no answer"

    def counted(key: str):
        def cell(r):
            if r is None or r[key] is None:
                return ""
            return r[key] if r["answerable"] else f"{r[key]} (after the change)"

        return cell

    parts = [
        "# Hidden questions",
        "Five questions written after the models were frozen (design 12.5). Each layer either "
        "answers from the frozen model (pass or FAIL against the reference) or needs a "
        "change, measured as a hidden challenge: its diff, procedure and correctness are in "
        "that challenge's results.",
        _environment(document),
        _run(document),
        "## Answerable without a change",
        _per_question(records, verdict),
        "## SQL complexity",
        "Counted as for the main questions. Where a layer needed a change, the count is of "
        "the answer written after it.",
    ]
    for key, title in COMPLEXITY_MEASURES:
        parts += [f"### {title}", _per_question(records, counted(key))]
    failures = [r for r in records if r["answerable"] and not r["ok"]]
    for r in failures:
        problems = "; ".join(r["problems"]) or "no detail"
        parts.append(f"- {r['question']} {label(r['model'], r['layer'])}: {problems}")
    return "\n\n".join(parts) + "\n"


def report(results_dir: Path, charts: bool = True) -> list[Path]:
    """Write `<axis>.md` (and the charts) next to the JSON. Returns the files written."""
    documents = read_all(results_dir)
    if not documents:
        raise FileNotFoundError(f"no results in {results_dir}; run `museum bench` first")
    written = []
    for name, render in (
        ("correctness", correctness_md),
        ("consumption", consumption_md),
        ("production", production_md),
        ("hidden", hidden_md),
    ):
        text = render(documents)
        if text:
            path = results_dir / f"{name}.md"
            path.write_text(text, encoding="utf-8")
            written.append(path)
    if charts:
        from museum.report.charts import draw_all

        written += draw_all(documents, results_dir)
    return written
