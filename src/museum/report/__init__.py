"""`museum report`: turn the results JSON into markdown tables and charts.

One markdown file per axis (correctness, consumption, production, and evolution and
governance from the challenge results), and one for the hidden questions. Every table shows
one measure; no number is ever combined with another into a total or a score (design 12.7).
"""

from __future__ import annotations

import json
import statistics
from pathlib import Path

from museum.challenges.run import RESULT_VERSION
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


def read_challenges(folder: Path | None) -> list[dict]:
    """Every challenge result (`<id>/<model>.json`) in a folder; none if there is no folder."""
    if folder is None or not folder.is_dir():
        return []
    results = []
    for path in sorted(folder.glob("*/*.json")):
        result = json.loads(path.read_text(encoding="utf-8"))
        if result.get("result_version") != RESULT_VERSION:
            raise ValueError(
                f"{path} has result version {result.get('result_version')}, not "
                f"{RESULT_VERSION}; run the challenge again"
            )
        results.append(result)
    return results


def _per_challenge(results: list[dict], cell, models: list[str]) -> str:
    by_key = {(r["challenge"], r["model"]): r for r in results}
    challenges = sorted({r["challenge"] for r in results})
    rows = []
    for c in challenges:
        found = [by_key.get((c, m)) for m in models]
        rows.append([c, *["" if r is None else cell(r) for r in found]])
    return table(["Challenge", *models], rows)


def _answers(result: dict, new: bool) -> str:
    mine = [r for r in result["regression"] if r["new"] == new]
    if not mine:
        return ""
    text = f"{sum(r['ok'] for r in mine)} of {len(mine)} correct"
    overridden = sum(r["answer_overridden"] for r in mine)
    if not new and overridden:
        text += f", {overridden} rewritten"
    return text


def _files(diff: dict) -> str:
    return f"{diff['files_added']}, {diff['files_changed']}, {diff['files_deleted']}"


def _lines(diff: dict) -> str:
    return f"+{diff['lines_added']} -{diff['lines_removed']}"


def _share(diff: dict) -> str:
    share = diff["additive_share"]
    return "" if share is None else f"{share:.0%}"


def _procedure_seconds(result: dict) -> str:
    return _number(sum(step["wall_seconds"] for step in result["procedure"]), 1)


def _procedure_rows(result: dict) -> str:
    return f"{sum(step['rows_changed'] for step in result['procedure']):,}"


def _daily(result: dict) -> str:
    days = result["incremental"]
    if not days:
        return ""
    seconds = [d["seconds"] for d in days]
    return (
        f"{_number(statistics.median(seconds), 2)} "
        f"({_number(min(seconds), 2)} to {_number(max(seconds), 2)})"
    )


def _daily_rows(result: dict) -> str:
    days = result["incremental"]
    return f"{statistics.median(d['rows_changed'] for d in days):,.0f}" if days else ""


def _measured(result: dict) -> str:
    storage = result["storage"]
    if not storage:
        return ""
    rows = sum(storage["rows"].values())
    return f"{_number(storage['compact_bytes'] / 2**20, 1)} MiB, {rows:,} rows"


def _wrong(results: list[dict]) -> list[str]:
    lines = []
    for result in sorted(results, key=lambda r: (r["challenge"], _sort_key(r["model"]))):
        for r in result["regression"]:
            if not r["ok"]:
                problems = "; ".join(r["problems"]) or "no detail"
                where = label(r["question"], r["layer"])
                lines.append(f"- {result['challenge']} {result['model']}, {where}: {problems}")
    return lines


CHALLENGE_GROUPS = (
    ("business_change", "Business changes"),
    ("extension", "Extensions"),
    ("hidden", "Changes for hidden questions"),
)

EVOLUTION_MEASURES = (
    (
        "Files added, changed, deleted",
        "Files of the model's overlay, answer files included, against the frozen repository "
        "(with the challenge's shared change applied, if it has one).",
        lambda r: _files(r["diff"]),
    ),
    ("dbt models touched", "Models added or changed.", lambda r: r["diff"]["dbt_models_touched"]),
    (
        "Lines added and removed",
        "Changed lines of every file in the overlay, after normalising line endings.",
        lambda r: _lines(r["diff"]),
    ),
    (
        "Additive share",
        "Lines added over all changed lines. 100% means the change only adds.",
        lambda r: _share(r["diff"]),
    ),
    (
        "Procedure wall seconds",
        "Every step of the solution's procedure, run on the extended data.",
        _procedure_seconds,
    ),
    (
        "Rows changed by the procedure",
        "Rows new or different in the model's file after the procedure.",
        _procedure_rows,
    ),
    (
        "Main answers",
        "Main questions still correct after the change, and how many answer files the "
        "solution had to rewrite.",
        lambda r: _answers(r, new=False),
    ),
    (
        "New answers",
        "The challenge's own questions, or the hidden questions it lets the model answer.",
        lambda r: _answers(r, new=True),
    ),
)


def evolution_md(results: list[dict]) -> str | None:
    """What a business change or an extension costs each model (design 2 and 10)."""
    results = [r for r in results if r["group"] != "governance"]
    if not results:
        return None
    parts = [
        "# Evolution",
        "Each challenge changes the business or adds a source after the models were frozen. "
        "A model's solution is an overlay of files on the frozen repository, measured as a "
        "diff, then run on the extended data (design 10.1). One table per measure; an empty "
        "cell means the model has no solution for that challenge.",
        _environment(results[0]),
    ]
    models = sorted({r["model"] for r in results}, key=_sort_key)
    for group, title in CHALLENGE_GROUPS:
        mine = [r for r in results if r["group"] == group]
        if not mine:
            continue
        parts.append(f"## {title}")
        for measure, explanation, cell in EVOLUTION_MEASURES:
            if measure == "New answers" and not any(_answers(r, new=True) for r in mine):
                continue
            parts += [f"### {measure}", explanation, _per_challenge(mine, cell, models)]
        new = [
            {**q, "question": f"{r['challenge']} {q['question']}", "model": r["model"]}
            for r in mine
            for q in r["regression"]
            if q["new"] and q["complexity"]
        ]
        if new:
            parts += [
                "### SQL complexity of the new answers",
                "Joins / lines after formatting, counted as for the main questions.",
                _per_question(
                    new,
                    lambda q: (
                        ""
                        if q is None
                        else f"{q['complexity']['joins']} / {q['complexity']['lines']}"
                    ),
                ),
            ]
        if any(r["incremental"] for r in mine):
            parts += [
                "### Daily load after the change",
                "Median seconds of one daily run of the whole model, min to max in brackets.",
                _per_challenge(mine, _daily, models),
                "### Rows changed per day after the change",
                _per_challenge(mine, _daily_rows, models),
            ]
        if any(r["storage"] for r in mine):
            parts += [
                "### Size of the new tables",
                "Compact size and rows of the tables the solution names as its own.",
                _per_challenge(mine, _measured, models),
            ]
        shared = {r["challenge"]: r["shared_diff"] for r in mine if r["shared_diff"]}
        if shared:
            parts.append(
                "\n".join(
                    f"- {c}: a shared change every model needs alike, measured apart: "
                    f"{d['files_added']} added and {d['files_changed']} changed files, "
                    f"{_lines(d)} lines."
                    for c, d in sorted(shared.items())
                )
            )
    wrong = _wrong(results)
    if wrong:
        parts += ["## Wrong answers", "\n".join(wrong)]
    return "\n\n".join(_blank_cells(parts)) + "\n"


def _blank_cells(parts: list[str]) -> list[str]:
    return parts


def governance_md(results: list[dict]) -> str | None:
    """Erasing personal data (design 10.3)."""
    results = [r for r in results if r["group"] == "governance"]
    if not results:
        return None
    parts = [
        "# Governance",
        "A governance challenge asks each model to erase personal data, history included. "
        "The model is scanned for the personal values before the procedure and after each "
        "step: every text column of every table, so the check is automatic and the same "
        "for every model (design 10.3).",
        _environment(results[0]),
    ]
    for challenge in sorted({r["challenge"] for r in results}):
        mine = sorted(
            (r for r in results if r["challenge"] == challenge),
            key=lambda r: _sort_key(r["model"]),
        )
        erasure = mine[0]["erasure"] or {}
        parts.append(f"## {challenge}")
        if "values" in erasure:
            parts.append(
                f"{erasure['values']:,} personal values to erase; "
                f"{erasure['skipped_shared']:,} more are shared with people who did not ask "
                "and are left out of the scan."
            )
        rows = []
        for r in mine:
            before = (r["erasure"] or {}).get("before", {})
            last = r["procedure"][-1].get("personal_data_left", {}) if r["procedure"] else {}
            purge = (r["erasure"] or {}).get("landing_purge")
            rows.append(
                [
                    r["model"],
                    len({key.split(".")[0] for key in before}),
                    f"{sum(before.values()):,}",
                    len(r["procedure"]),
                    _procedure_seconds(r),
                    _procedure_rows(r),
                    f"{sum(s['rows_removed'] for s in r['procedure']):,}",
                    "none" if not last else f"{sum(last.values()):,}",
                    "" if purge is None else _number(purge["wall_seconds"], 1),
                    _answers(r, new=False),
                ]
            )
        parts += [
            "### Erasure",
            "Cells are rows times columns holding a personal value. The landing purge "
            "rewrites the archived extracts, timed apart.",
            table(
                [
                    "Model",
                    "Tables holding personal data",
                    "Cells before",
                    "Steps",
                    "Procedure wall seconds",
                    "Rows changed",
                    "Rows removed",
                    "Cells left after",
                    "Landing purge seconds",
                    "Main answers",
                ],
                rows,
            ),
        ]
        steps = []
        for r in mine:
            for step in r["procedure"]:
                left = step.get("personal_data_left")
                steps.append(
                    [
                        r["model"],
                        step["name"],
                        step["kind"],
                        _number(step["wall_seconds"], 1),
                        f"{step['rows_changed']:,}",
                        f"{step['rows_removed']:,}",
                        "" if left is None else f"{sum(left.values()):,}",
                    ]
                )
        parts += [
            "### Steps",
            table(
                [
                    "Model",
                    "Step",
                    "Kind",
                    "Wall seconds",
                    "Rows changed",
                    "Rows removed",
                    "Cells left after",
                ],
                steps,
            ),
            "### Change to the model",
            table(
                [
                    "Model",
                    "Files added, changed, deleted",
                    "Lines added and removed",
                    "Additive share",
                ],
                [
                    [r["model"], _files(r["diff"]), _lines(r["diff"]), _share(r["diff"])]
                    for r in mine
                ],
            ),
        ]
        purge = erasure.get("landing_purge")
        if purge:
            parts.append(
                f"The landing purge rewrote {purge['files_rewritten']:,} files and blanked "
                f"{purge['rows_purged']:,} rows."
            )
    wrong = _wrong(results)
    if wrong:
        parts += ["## Wrong answers", "\n".join(wrong)]
    return "\n\n".join(parts) + "\n"


def report(
    results_dir: Path, challenges_dir: Path | None = None, charts: bool = True
) -> list[Path]:
    """Write `<axis>.md` (and the charts) next to the JSON. Returns the files written.

    `challenges_dir` holds the challenge results (`<id>/<model>.json`), for the evolution and
    governance pages; they are left out when it is missing.
    """
    documents = read_all(results_dir)
    if not documents:
        raise FileNotFoundError(f"no results in {results_dir}; run `museum bench` first")
    challenges = read_challenges(challenges_dir)
    written = []
    for name, text in (
        ("correctness", correctness_md(documents)),
        ("consumption", consumption_md(documents)),
        ("production", production_md(documents)),
        ("evolution", evolution_md(challenges)),
        ("governance", governance_md(challenges)),
        ("hidden", hidden_md(documents)),
    ):
        if text:
            path = results_dir / f"{name}.md"
            path.write_text(text, encoding="utf-8")
            written.append(path)
    if charts:
        from museum.report.charts import draw_all

        written += draw_all(documents, results_dir)
    return written
