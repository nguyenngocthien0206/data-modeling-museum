"""Charts for the report, drawn with matplotlib.

One color per model in every chart (a fixed categorical order, checked for color-blind
separation); a model's core layer is the same color with a hatch, so color always means
the model. Every chart sits next to a markdown table with the same numbers.
"""

from __future__ import annotations

import statistics
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

from museum.report import _sort_key, answer_labels, label  # noqa: E402

MODEL_COLORS = {"3nf": "#257de0", "kimball": "#f47230", "data_vault": "#00b894", "obt": "#f2a600"}
OTHER_COLOR = "#8a8a8a"
TEXT = "#333333"
GRID = "#e5e5e5"


def color(model: str) -> str:
    return MODEL_COLORS.get(model, OTHER_COLOR)


def _style(ax, title: str, ylabel: str) -> None:
    ax.set_title(title, loc="left", color=TEXT, fontsize=11)
    ax.set_ylabel(ylabel, color=TEXT)
    ax.tick_params(colors=TEXT, labelsize=8)
    ax.grid(axis="y", color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    for side in ("top", "right"):
        ax.spines[side].set_visible(False)
    for side in ("left", "bottom"):
        ax.spines[side].set_color(GRID)


def _grouped(ax, groups: list[str], series: list[tuple[str, str | None, list]], errors=None):
    """Bars grouped by `groups`, one bar per (model, layer) series."""
    width = 0.8 / max(len(series), 1)
    for i, (model, layer, values) in enumerate(series):
        xs = [g + (i - (len(series) - 1) / 2) * width for g in range(len(groups))]
        heights = [v or 0 for v in values]
        ax.bar(
            xs,
            heights,
            width=width * 0.9,
            color=color(model),
            hatch="//" if layer == "core" else None,
            edgecolor="white",
            linewidth=1,
            label=label(model, layer),
        )
        if errors:
            low, high = errors[i]
            ax.errorbar(
                xs,
                heights,
                yerr=[
                    [h - (lo or h) for h, lo in zip(heights, low, strict=True)],
                    [(hi or h) - h for h, hi in zip(heights, high, strict=True)],
                ],
                fmt="none",
                ecolor=TEXT,
                elinewidth=0.8,
                capsize=2,
            )
    ax.set_xticks(range(len(groups)), groups)
    ax.legend(frameon=False, fontsize=8)


def _save(fig, path: Path) -> Path:
    fig.tight_layout()
    fig.savefig(path, dpi=120, facecolor="white")
    plt.close(fig)
    return path


def complexity_chart(records: list[dict], path: Path) -> Path:
    questions = sorted({r["question"] for r in records})
    by_key = {(r["question"], r["model"], r["layer"]): r["joins"] for r in records}
    series = [
        (m, layer, [by_key.get((q, m, layer)) for q in questions])
        for m, layer in answer_labels(records)
    ]
    fig, ax = plt.subplots(figsize=(9, 3.6))
    _grouped(ax, questions, series)
    _style(ax, "Joins per question", "joins")
    return _save(fig, path)


def query_time_chart(records: list[dict], path: Path) -> Path:
    questions = sorted({r["question"] for r in records})
    by_key = {(r["question"], r["model"], r["layer"]): r for r in records}
    series, errors = [], []
    for m, layer in answer_labels(records):
        rows = [by_key.get((q, m, layer)) or {} for q in questions]
        series.append((m, layer, [r.get("median_ms") for r in rows]))
        errors.append(([r.get("min_ms") for r in rows], [r.get("max_ms") for r in rows]))
    fig, ax = plt.subplots(figsize=(9, 3.6))
    _grouped(ax, questions, series, errors)
    _style(ax, "Median query time per question (min to max)", "milliseconds")
    return _save(fig, path)


def build_chart(records: list[dict], path: Path) -> Path:
    models = sorted({r["model"] for r in records if r["model"] != "staging"}, key=_sort_key)
    full = {r["model"]: r["seconds"] for r in records if r["kind"] == "full"}
    daily = {
        m: statistics.median(
            r["seconds"] for r in records if r["model"] == m and r["kind"] == "incremental"
        )
        for m in models
        if any(r["model"] == m and r["kind"] == "incremental" for r in records)
    }
    fig, ax = plt.subplots(figsize=(6, 3.6))
    xs = range(len(models))
    ax.bar(
        [x - 0.2 for x in xs],
        [full.get(m, 0) for m in models],
        width=0.38,
        color=[color(m) for m in models],
        edgecolor="white",
        label="full build",
    )
    ax.bar(
        [x + 0.2 for x in xs],
        [daily.get(m, 0) for m in models],
        width=0.38,
        color=[color(m) for m in models],
        edgecolor="white",
        hatch="..",
        label="daily incremental (median)",
    )
    ax.set_xticks(list(xs), models)
    legend = ax.legend(frameon=False, fontsize=8)
    for handle in legend.legend_handles:
        handle.set_facecolor(OTHER_COLOR)
    _style(ax, "Full build and daily incremental time", "seconds")
    return _save(fig, path)


def storage_chart(records: list[dict], path: Path) -> Path:
    records = sorted(records, key=lambda r: _sort_key(r["model"]))
    models = [r["model"] for r in records]
    fig, ax = plt.subplots(figsize=(6, 3.6))
    ax.bar(
        models,
        [r["file_bytes"] / 2**20 for r in records],
        width=0.5,
        color=[color(m) for m in models],
        edgecolor="white",
    )
    _style(ax, "Compact file size per model", "MiB")
    return _save(fig, path)


def draw_all(documents: dict, out: Path) -> list[Path]:
    drawn = []
    if "complexity" in documents:
        drawn.append(
            complexity_chart(documents["complexity"]["records"], out / "complexity_joins.png")
        )
    if "query_time" in documents:
        drawn.append(query_time_chart(documents["query_time"]["records"], out / "query_time.png"))
    if "build" in documents:
        drawn.append(build_chart(documents["build"]["records"], out / "build_time.png"))
    if "storage" in documents:
        drawn.append(storage_chart(documents["storage"]["records"], out / "storage.png"))
    return drawn
