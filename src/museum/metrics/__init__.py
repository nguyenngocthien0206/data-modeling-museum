"""`museum bench`: measure the built models and write one JSON per metric.

Steps run in this order whatever `only` lists: `build` first (it rebuilds the model, and
its last step is a plain full build), then `storage`, `code` (reads what dbt compiled),
`complexity` and `timing` (which also writes the correctness matrix it is gated on), then
`hidden`: correctness and complexity of the hidden questions (design 12.5), kept apart from
the main ones.
"""

from __future__ import annotations

from pathlib import Path

from museum.metrics import (
    build_time,
    code_size,
    hidden,
    query_time,
    results,
    sql_complexity,
    storage,
)
from museum.questions.runner import verify
from museum.warehouse import BUILT_MODELS, Paths

STEPS = ("build", "storage", "code", "complexity", "timing", "hidden")


def bench(
    paths: Paths,
    scale: str,
    models: list[str] | None = None,
    only: list[str] | None = None,
    days: int = build_time.INCREMENTAL_DAYS,
) -> list[Path]:
    models = models or [m for m in BUILT_MODELS if m != "staging"]
    unknown = set(only or ()) - set(STEPS)
    if unknown:
        raise ValueError(f"unknown metrics {sorted(unknown)}; choose from {', '.join(STEPS)}")
    steps = [step for step in STEPS if not only or step in only]
    out = paths.results
    written = []

    if "build" in steps:
        records = build_time.measure(models, paths, days)
        written.append(results.write(out, "build", scale, records, {"incremental_days": days}))
    if "storage" in steps:
        records = [storage.measure(model, paths) for model in models]
        written.append(results.write(out, "storage", scale, records))
    if "code" in steps:
        compiled = paths.dbt_target / "compiled" / "museum"
        records = [code_size.measure(model, compiled_dir=compiled) for model in models]
        written.append(results.write(out, "code_size", scale, records))
    if "complexity" in steps:
        records = sql_complexity.measure_answers(models)
        written.append(results.write(out, "complexity", scale, records))
    if "timing" in steps:
        verdicts = [v for model in models for v in verify(paths, model)]
        correctness = [
            {
                "question": v.question.id,
                "model": v.answer.model,
                "layer": v.answer.layer,
                "ok": v.comparison.ok,
                "problems": v.comparison.problems[:10],
            }
            for v in verdicts
        ]
        written.append(results.write(out, "correctness", scale, correctness))
        records = [r for model in models for r in query_time.time_model(model, verdicts, paths)]
        written.append(results.write(out, "query_time", scale, records, query_time.SETTINGS))
    if "hidden" in steps:
        records = hidden.measure_hidden(paths, models)
        written.append(results.write(out, "hidden", scale, records))
    return written
