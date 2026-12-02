"""Session fixtures shared by every test package: the small profile, generated once."""

from pathlib import Path

import duckdb
import pytest

from museum.cli import main
from museum.generator import landing_root, load_profile, manifest_path
from museum.warehouse import Paths

from .helpers import connect


@pytest.fixture(scope="session")
def small_data_dir(tmp_path_factory) -> Path:
    """The small profile generated once per test session, through the CLI."""
    data_dir = tmp_path_factory.mktemp("data")
    assert main(["generate", "--scale", "small", "--data-dir", str(data_dir)]) == 0
    return data_dir


@pytest.fixture(scope="session")
def small_landing(small_data_dir) -> Path:
    return landing_root(small_data_dir, load_profile("small"))


@pytest.fixture(scope="session")
def small_manifest(small_data_dir) -> Path:
    return manifest_path(small_data_dir, load_profile("small"))


@pytest.fixture(scope="session")
def small(small_landing) -> duckdb.DuckDBPyConnection:
    return connect(small_landing)


@pytest.fixture(scope="session")
def small_staging(small_data_dir) -> Paths:
    """Staging built (models and dbt tests) on the small profile, through the CLI."""
    args = ["build", "--model", "staging", "--scale", "small", "--data-dir", str(small_data_dir)]
    assert main(args) == 0
    return Paths.for_scale(small_data_dir, "small")


@pytest.fixture(scope="session")
def small_kimball(small_staging, small_data_dir) -> Paths:
    """The Kimball model built (models and dbt tests) on the small profile, through the CLI."""
    args = ["build", "--model", "kimball", "--scale", "small", "--data-dir", str(small_data_dir)]
    assert main(args) == 0
    return small_staging


@pytest.fixture(scope="session")
def small_3nf(small_staging, small_data_dir) -> Paths:
    """The 3NF model (EDW core and mart) built with its dbt tests on the small profile."""
    args = ["build", "--model", "3nf", "--scale", "small", "--data-dir", str(small_data_dir)]
    assert main(args) == 0
    return small_staging


@pytest.fixture(scope="session")
def small_data_vault(small_staging, small_data_dir) -> Paths:
    """The Data Vault model (raw vault, business vault, mart) built with its dbt tests."""
    args = ["build", "--model", "data_vault", "--scale", "small", "--data-dir", str(small_data_dir)]
    assert main(args) == 0
    return small_staging


@pytest.fixture(scope="session")
def small_obt(small_staging, small_data_dir) -> Paths:
    """The OBT model (intermediate layer and wide tables) built with its dbt tests."""
    args = ["build", "--model", "obt", "--scale", "small", "--data-dir", str(small_data_dir)]
    assert main(args) == 0
    return small_staging


def attach(paths: Paths, *models: str) -> duckdb.DuckDBPyConnection:
    """In-memory DuckDB with the given model files attached read-only, by catalog name."""
    con = duckdb.connect()
    for model in models:
        database = paths.database(model)
        con.execute(f"attach '{database.as_posix()}' as {database.stem} (read_only)")
    return con
