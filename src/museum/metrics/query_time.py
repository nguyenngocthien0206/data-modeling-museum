"""Query time of every answer (design 9.2).

Each model's answers run in a child process that opens only that model's DuckDB file,
read-only, with fixed `threads` and `memory_limit`. One warm-up run, then timed runs;
median, min and max are kept. An answer that does not match the reference is not timed
at all: a fast wrong answer is not a result (correct before fast).

Run as a module, this file is the child process: a JSON job on stdin, timings on stdout.
"""

from __future__ import annotations

import json
import statistics
import subprocess
import sys
import time

import duckdb

from museum.questions.runner import Verdict
from museum.warehouse import Paths

SETTINGS = {"threads": 4, "memory_limit": "4GB", "warmup_runs": 1, "timed_runs": 5}


def time_model(model: str, verdicts: list[Verdict], paths: Paths) -> list[dict]:
    """Time this model's answers that match the reference; record the others as skipped."""
    mine = [v for v in verdicts if v.answer.model == model]
    job = {
        "database": str(paths.database(model)),
        **SETTINGS,
        "queries": [
            {"key": i, "sql": v.answer.path.read_text(encoding="utf-8")}
            for i, v in enumerate(mine)
            if v.comparison.ok
        ],
    }
    timings = run_child(job)["timings"] if job["queries"] else {}
    records = []
    for i, verdict in enumerate(mine):
        timing = timings.get(str(i))
        records.append(
            {
                "question": verdict.question.id,
                "model": model,
                "layer": verdict.answer.layer,
                "status": "timed" if timing else "skipped: answer does not match the reference",
                "median_ms": timing["median_ms"] if timing else None,
                "min_ms": timing["min_ms"] if timing else None,
                "max_ms": timing["max_ms"] if timing else None,
                "runs": timing["runs"] if timing else 0,
                "rows": timing["rows"] if timing else None,
            }
        )
    return records


def run_child(job: dict) -> dict:
    completed = subprocess.run(
        [sys.executable, "-m", "museum.metrics.query_time"],
        input=json.dumps(job),
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )
    if completed.returncode != 0:
        raise RuntimeError(f"query timing failed:\n{completed.stderr}")
    return json.loads(completed.stdout)


def _child(job: dict) -> dict:
    config = {"threads": job["threads"], "memory_limit": job["memory_limit"]}
    with duckdb.connect(job["database"], read_only=True, config=config) as con:
        # DuckDB draws a progress bar on stdout for queries over two seconds, which would
        # mix into the JSON this process writes there.
        con.execute("set enable_progress_bar = false")
        databases = [
            row[0]
            for row in con.execute(
                "select database_name from duckdb_databases() where not internal"
            ).fetchall()
        ]
        timings = {}
        for query in job["queries"]:
            for _ in range(job["warmup_runs"]):
                con.execute(query["sql"]).fetchall()
            elapsed = []
            for _ in range(job["timed_runs"]):
                start = time.perf_counter()
                rows = len(con.execute(query["sql"]).fetchall())
                elapsed.append((time.perf_counter() - start) * 1000)
            timings[str(query["key"])] = {
                "median_ms": round(statistics.median(elapsed), 3),
                "min_ms": round(min(elapsed), 3),
                "max_ms": round(max(elapsed), 3),
                "runs": len(elapsed),
                "rows": rows,
            }
    return {"databases": databases, "timings": timings}


if __name__ == "__main__":
    json.dump(_child(json.loads(sys.stdin.read())), sys.stdout)
    sys.stdout.write("\n")
