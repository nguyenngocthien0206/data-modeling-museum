"""Run the dbt project in `warehouse/` against one scale's data.

Paths reach dbt through environment variables read by `profiles.yml` and the landing
source; dbt's own target and log folders go next to the DuckDB files, so a build never
writes into the repository.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
from dataclasses import dataclass
from datetime import date
from pathlib import Path

PROJECT_DIR = Path(__file__).resolve().parents[2] / "warehouse"

# Model id (CLI, folders, docs) -> DuckDB file and catalog name. A catalog cannot start
# with a digit, so the 3NF model lives in `three_nf` (ADR-0005).
DATABASES = {
    "staging": "staging",
    "3nf": "three_nf",
    "kimball": "kimball",
    "data_vault": "data_vault",
    "obt": "obt",
}
BUILT_MODELS = ("staging", "3nf", "kimball", "data_vault", "obt")  # dbt folders that exist so far


@dataclass(frozen=True)
class Paths:
    landing: Path
    warehouse: Path

    @classmethod
    def for_scale(cls, data_dir: Path, scale: str, warehouse: Path | None = None) -> Paths:
        root = Path(data_dir) / scale
        return cls(landing=root / "landing", warehouse=Path(warehouse or root / "warehouse"))

    @property
    def results(self) -> Path:
        """Where `museum bench` writes JSON and `museum report` writes tables and charts."""
        return self.warehouse.parent / "results"

    @property
    def dbt_target(self) -> Path:
        return self.warehouse / ".dbt" / "target"

    def database(self, model: str) -> Path:
        return self.warehouse / f"{DATABASES[model]}.duckdb"


class BuildError(RuntimeError):
    """dbt reported a failure."""


def run_dbt(
    command: list[str],
    paths: Paths,
    as_of: date | None = None,
    project_dir: Path = PROJECT_DIR,
) -> dict:
    """Run dbt in its own process and return its `run_results.json`.

    dbt-duckdb keeps its DuckDB connection open for the life of the process, so running it
    in-process would lock the files against anyone reading them afterwards (tests, the
    question runner). A child process also keeps build timings free of our own overhead.
    """
    if not paths.landing.is_dir():
        raise BuildError(f"no landing at {paths.landing}; run `museum generate` first")
    paths.warehouse.mkdir(parents=True, exist_ok=True)
    env = {
        **os.environ,
        "MUSEUM_LANDING_DIR": paths.landing.resolve().as_posix(),
        "MUSEUM_WAREHOUSE_DIR": paths.warehouse.resolve().as_posix(),
        "DBT_SEND_ANONYMOUS_USAGE_STATS": "false",
    }
    dbt_dir = paths.dbt_target.parent
    variables = {"as_of_load_date": as_of.isoformat() if as_of else None}
    args = [
        sys.executable,
        "-c",
        "import sys; from dbt.cli.main import cli; sys.exit(cli())",
        *command,
        "--project-dir",
        str(project_dir),
        "--profiles-dir",
        str(project_dir),
        "--target-path",
        str(dbt_dir / "target"),
        "--log-path",
        str(dbt_dir / "logs"),
        "--vars",
        json.dumps(variables),
    ]
    sys.stdout.flush()  # keep our own output ahead of dbt's when stdout is a pipe
    completed = subprocess.run(args, env=env, check=False)
    if completed.returncode != 0:
        log = dbt_dir / "logs" / "dbt.log"
        raise BuildError(f"dbt {' '.join(command)} failed (exit {completed.returncode}); see {log}")
    results = dbt_dir / "target" / "run_results.json"
    return json.loads(results.read_text(encoding="utf-8")) if results.exists() else {}


def build(
    model: str | None, paths: Paths, as_of: date | None = None, full_refresh: bool = False
) -> list[str]:
    """`dbt build` (models and tests) for one model, or for everything built so far.

    Staging views are always recreated first, so a model and the staging it reads see the
    same `as_of` date. Staging's own tests only run when staging itself is the target.
    """
    targets = [model] if model else list(BUILT_MODELS)
    for target in targets:
        if target not in BUILT_MODELS:
            raise NotImplementedError(f"model {target!r} is not implemented yet")
    # Cautious: a test runs only when every model it reads is selected (or the test itself
    # is), so building staging never drags in a model's tests that also read staging.
    cautious = ["--indirect-selection", "cautious"]
    staging_command = "build" if "staging" in targets else "run"
    run_dbt([staging_command, "--select", "path:models/staging", *cautious], paths, as_of)
    for target in (t for t in targets if t != "staging"):
        command = ["build", "--select", f"path:models/{target} path:tests/{target}", *cautious]
        if full_refresh:
            command.append("--full-refresh")
        run_dbt(command, paths, as_of)
    return targets
