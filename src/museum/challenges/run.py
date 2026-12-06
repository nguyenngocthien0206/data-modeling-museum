"""`museum challenge run`: one challenge on one model, in a throwaway workspace (design 10.1).

1. Copy the frozen `warehouse/` and `questions/` and the model's built DuckDB files into a
   temporary folder; the base landing is linked in, never modified.
2. Generate the challenge data on top of the base landing (`data.py`).
3. Apply the challenge's shared overlay (`shared/`: a change every model needs alike, such
   as staging for a new source column), then the model's overlay. The shared diff is
   measured against the frozen repository and reported apart; the model's diff is measured
   against the repository with the shared overlay applied, so it holds only the model's work.
4. Recreate the staging views over the extended landing (setup, not timed), then run the
   solution's `procedure.yaml` step by step, timing each step and counting the rows it
   changed in the model's file. This is the cost of carrying out the change.
5. Run the new questions and the main questions against oracles recomputed on the
   extended data, recording which answer files the solution had to override, and the SQL
   complexity of every answer to a new question.
6. If the solution names `measured_tables`, report their compact size and rows. If the
   challenge sets `incremental_days`, replay that many last days one daily load at a time
   (as `museum bench` does) and record each day's time and rows changed.

Governance challenges (design 10.3) may give `data.py` two more functions. With
`personal_values(landing, staging)`, the values that must disappear are collected after
the staging setup, the model is scanned for them before the procedure, and again after each
step. With `purge(landing)`, the landing archive is purged before the procedure, timed and
reported apart. The purge must replace files, never write into them: the base landing is
linked in.

A hidden challenge (design 12.5) has no data.py: the landing is not extended. Its hidden
questions are loaded from the workspace, so the answer files its solution adds are the ones
checked, and they are reported next to the main questions.

Nothing outside the workspace is written except the result JSON.
"""

from __future__ import annotations

import importlib.util
import json
import os
import shlex
import shutil
import sys
import tempfile
import time
from dataclasses import asdict
from datetime import UTC, datetime
from pathlib import Path

import duckdb

from museum.challenges import overlay
from museum.challenges.erasure import scan
from museum.challenges.spec import Challenge, ChallengeError
from museum.metrics import build_time
from museum.metrics.build_time import table_changes
from museum.metrics.results import environment
from museum.metrics.sql_complexity import measure
from museum.metrics.storage import tables_size
from museum.questions import discover, discover_hidden
from museum.questions.runner import verify
from museum.warehouse import PROJECT_DIR, Paths, run_dbt

REPO = PROJECT_DIR.parent
RESULT_VERSION = 4


def copy_repository(target: Path) -> None:
    """The frozen `warehouse/` and `questions/`, without dbt's own output folders."""
    shutil.copytree(
        REPO / "warehouse",
        target / "warehouse",
        ignore=shutil.ignore_patterns("target", "logs", "dbt_packages"),
    )
    shutil.copytree(REPO / "questions", target / "questions")


def model_diff(challenge: Challenge, model: str) -> str:
    """The unified diff of one model's overlay (or of `shared`), as a reviewer reads it."""
    if model == "shared":
        if not challenge.shared:
            raise ChallengeError(f"{challenge.id} has no shared overlay")
        return overlay.unified_diff(challenge.shared, REPO)
    solution = challenge.solution(model)
    if not solution.is_dir():
        raise ChallengeError(f"{challenge.id} has no solution for {model}")
    if not challenge.shared:
        return overlay.unified_diff(solution, REPO)
    with tempfile.TemporaryDirectory() as tmp:
        base = Path(tmp)
        copy_repository(base)
        overlay.apply(challenge.shared, base)
        return overlay.unified_diff(solution, base)


def link_tree(source: Path, target: Path) -> None:
    """Mirror a folder with hard links (copies where links are not possible)."""
    for path in source.rglob("*"):
        if path.is_file():
            destination = target / path.relative_to(source)
            destination.parent.mkdir(parents=True, exist_ok=True)
            try:
                os.link(path, destination)
            except OSError:
                shutil.copy2(path, destination)


def _fingerprint(folder: Path) -> dict[str, tuple[int, int]]:
    return {
        p.relative_to(folder).as_posix(): (p.stat().st_size, p.stat().st_mtime_ns)
        for p in folder.rglob("*")
        if p.is_file()
    }


def load_data_module(challenge: Challenge):
    """The challenge's data.py as a module, without writing a __pycache__ next to it."""
    spec = importlib.util.spec_from_file_location(
        f"challenge_data_{challenge.id.strip('_')}", challenge.folder / "data.py"
    )
    module = importlib.util.module_from_spec(spec)
    writes_bytecode = sys.dont_write_bytecode
    sys.dont_write_bytecode = True
    try:
        spec.loader.exec_module(module)
    finally:
        sys.dont_write_bytecode = writes_bytecode
    return module


def extend_landing(challenge: Challenge, landing: Path, scale: str) -> list[str]:
    """Run the challenge's data.py; it may only add files. Returns the files it added."""
    if not challenge.has_data:
        return []
    before = _fingerprint(landing)
    load_data_module(challenge).extend(landing, challenge.seed, scale)
    after = _fingerprint(landing)
    touched = [name for name, stamp in before.items() if after.get(name) != stamp]
    if touched:
        raise ChallengeError(f"{challenge.id}: data.py changed base extracts: {touched[:5]}")
    return sorted(set(after) - set(before))


def _run_step(
    step, paths: Paths, project: Path, solution: Path, model: str, personal: list[str] | None
) -> dict:
    database = paths.database(model)
    with tempfile.TemporaryDirectory() as scratch:
        before = Path(scratch) / database.name
        shutil.copyfile(database, before)
        start = time.perf_counter()
        if step.kind == "dbt":
            results = run_dbt(shlex.split(step.value), paths, project_dir=project)
            nodes = len(results.get("results", []))
        else:
            script = (solution / step.value).read_text(encoding="utf-8")
            with duckdb.connect(str(database)) as con:
                con.execute(script)
            nodes = None
        wall = round(time.perf_counter() - start, 3)
        tables = table_changes(before, database)
    record = {
        "name": step.name,
        "kind": step.kind,
        "command": step.value,
        "wall_seconds": wall,
        "nodes": nodes,
        "rows_changed": sum(t["changed"] for t in tables.values()),
        "rows_removed": sum(t["removed"] for t in tables.values()),
        "tables": tables,
    }
    if personal is not None:
        record["personal_data_left"] = scan(database, personal)
    return record


def _prepare_erasure(
    challenge: Challenge, paths: Paths, model: str
) -> tuple[list[str] | None, dict | None]:
    """Collect the personal values and scan the model, then purge the landing (10.3)."""
    personal, erasure = None, None
    if not challenge.has_data:
        return personal, erasure
    data = load_data_module(challenge)
    if hasattr(data, "personal_values"):
        personal, skipped = data.personal_values(paths.landing, paths.database("staging"))
        erasure = {
            "values": len(personal),
            "skipped_shared": skipped,
            "before": scan(paths.database(model), personal),
        }
    if hasattr(data, "purge"):
        start = time.perf_counter()
        purged = data.purge(paths.landing)
        erasure = {
            **(erasure or {}),
            "landing_purge": {"wall_seconds": round(time.perf_counter() - start, 3), **purged},
        }
    return personal, erasure


def _is_built(database: Path) -> bool:
    """The file exists and holds tables or views. Building one model makes dbt attach, and
    so create, an empty file for every other model."""
    if not database.exists():
        return False
    with duckdb.connect(str(database), read_only=True) as con:
        tables = con.execute("select count(*) from duckdb_tables()").fetchone()[0]
        views = con.execute("select count(*) from duckdb_views() where not internal").fetchone()[0]
    return tables + views > 0


def _answer_file(verdict, workspace: Path) -> str:
    """The answer file's path as the overlay names it (`questions/...`)."""
    path = verdict.answer.path
    if path.is_relative_to(workspace):
        return path.relative_to(workspace).as_posix()
    return f"questions/{verdict.question.folder.name}/{path.name}"


def run(challenge: Challenge, model: str, data_dir: Path, scale: str) -> dict:
    solution = challenge.solution(model)
    if not solution.is_dir():
        raise ChallengeError(f"{challenge.id} has no solution for {model}")
    procedure = challenge.procedure(model)
    base = Paths.for_scale(data_dir, scale)
    for needed in (base.database("staging"), base.database(model)):
        if not _is_built(needed):
            raise ChallengeError(f"{needed} is missing or empty; run `museum build` first")

    shared = challenge.shared
    shared_found = overlay.changes(shared, REPO) if shared else []
    with tempfile.TemporaryDirectory(prefix=f"museum-{challenge.id}-") as tmp:
        workspace = Path(tmp)
        copy_repository(workspace)
        if shared:
            overlay.apply(shared, workspace)
        found = overlay.changes(solution, workspace)
        paths = Paths(landing=workspace / "data" / "landing", warehouse=workspace / "data" / "wh")
        link_tree(base.landing, paths.landing)
        paths.warehouse.mkdir(parents=True)
        for name in ("staging", model):
            shutil.copyfile(base.database(name), paths.database(name))

        added = extend_landing(challenge, paths.landing, scale)
        overlay.apply(solution, workspace)
        project = workspace / "warehouse"
        run_dbt(["run", "--select", "path:models/staging"], paths, project_dir=project)
        personal, erasure = _prepare_erasure(challenge, paths, model)
        steps = [_run_step(step, paths, project, solution, model, personal) for step in procedure]

        main = [
            q
            for q in discover(workspace / "questions")
            if challenge.regression is None or q.id in challenge.regression
        ]
        in_workspace = discover_hidden(workspace / "questions" / "hidden")
        hidden = [q for q in in_workspace if q.id in challenge.hidden]
        if len(hidden) != len(challenge.hidden):
            raise ChallengeError(f"{challenge.id}: hidden questions not found: {challenge.hidden}")
        verdicts = verify(paths, model, questions=[*challenge.questions, *hidden, *main])
        answer_files = {v.answer.path: _answer_file(v, workspace) for v in verdicts}
        new_ids = {q.id for q in challenge.questions} | set(challenge.hidden)
        complexity = {
            v.answer.path: asdict(measure(v.answer.path.read_text(encoding="utf-8")))
            for v in verdicts
            if v.question.id in new_ids
        }

        measured = challenge.measured_tables(model)
        storage = tables_size(paths.database(model), measured) if measured else None
        daily = (
            build_time.incremental(model, paths, challenge.incremental_days, project)
            if challenge.incremental_days
            else []
        )

    overridden = {c.path for c in found if c.path.startswith("questions/")}
    return {
        "result_version": RESULT_VERSION,
        "challenge": challenge.id,
        "group": challenge.group,
        "model": model,
        "scale": scale,
        "generated_at": datetime.now(UTC).isoformat(timespec="seconds"),
        "environment": environment(),
        "extracts_added": len(added),
        "diff": overlay.metrics(found).as_dict(),
        "changes": [c.__dict__ for c in found],
        "shared_diff": overlay.metrics(shared_found).as_dict() if shared else None,
        "shared_changes": [c.__dict__ for c in shared_found],
        "procedure": steps,
        "storage": storage,
        "incremental": daily,
        "erasure": erasure,
        "regression": [
            {
                "question": v.question.id,
                "layer": v.answer.layer,
                "new": v.question.id in new_ids,
                "ok": v.comparison.ok,
                "answer_overridden": answer_files[v.answer.path] in overridden,
                "problems": v.comparison.problems[:10],
                "complexity": complexity.get(v.answer.path),
            }
            for v in verdicts
        ],
    }


def write(result: dict, data_dir: Path) -> Path:
    out = Path(data_dir) / result["scale"] / "challenges" / result["challenge"]
    out.mkdir(parents=True, exist_ok=True)
    path = out / f"{result['model']}.json"
    path.write_text(json.dumps(result, indent=2, default=str) + "\n", encoding="utf-8")
    return path
