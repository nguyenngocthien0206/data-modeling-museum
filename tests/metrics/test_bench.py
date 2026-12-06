"""`museum bench` on the Kimball model at small, on a copy of the built warehouse."""

import dataclasses
import shutil

import duckdb
import pytest

from museum.metrics import bench, query_time
from museum.metrics.results import read_all, validate
from museum.questions.compare import Comparison
from museum.questions.runner import verify
from museum.warehouse import Paths

METRICS = {"build", "storage", "code_size", "complexity", "correctness", "query_time", "hidden"}


@pytest.fixture(scope="module")
def bench_paths(small_kimball, tmp_path_factory) -> Paths:
    """A private copy, because bench rebuilds the model several times."""
    root = tmp_path_factory.mktemp("bench")
    shutil.copytree(small_kimball.warehouse, root / "warehouse")
    return Paths(landing=small_kimball.landing, warehouse=root / "warehouse")


@pytest.fixture(scope="module")
def documents(bench_paths) -> dict:
    written = bench(bench_paths, "small", models=["kimball"], days=1)
    assert {p.stem for p in written} == METRICS
    return read_all(bench_paths.results)


def test_every_file_follows_the_schema(documents):
    assert set(documents) == METRICS
    for document in documents.values():
        assert validate(document) == []
        assert document["records"]


def test_machine_spec_and_versions_are_recorded(documents):
    for document in documents.values():
        environment = document["environment"]
        assert environment["machine"]["cores"] > 0
        assert environment["machine"]["cpu"]
        for package in ("duckdb", "dbt-core", "dbt-duckdb", "sqlglot"):
            assert environment["versions"][package]
    assert documents["query_time"]["environment"]["settings"]["timed_runs"] == 5


def test_build_records_full_and_incremental(documents):
    records = documents["build"]["records"]
    kinds = {(r["model"], r["kind"]) for r in records}
    assert kinds == {("kimball", "incremental"), ("staging", "full"), ("kimball", "full")}
    for r in records:
        assert r["seconds"] > 0 and r["wall_seconds"] >= r["seconds"] > 0
    daily = [r for r in records if r["kind"] == "incremental"]
    assert len(daily) == 1 and daily[0]["rows_changed"] > 0


def test_every_kimball_answer_is_correct_and_timed(documents):
    assert all(r["ok"] for r in documents["correctness"]["records"])
    timed = documents["query_time"]["records"]
    assert len(timed) == 10
    assert all(
        r["status"] == "timed" and r["min_ms"] <= r["median_ms"] <= r["max_ms"] for r in timed
    )


def test_hidden_questions_are_measured_apart(documents):
    records = documents["hidden"]["records"]
    assert [r["question"] for r in records] == [f"h{i:02d}" for i in range(1, 6)]
    assert all(r["answerable"] and r["ok"] and r["overlay"] is None for r in records)
    assert all(r["joins"] is not None for r in records)
    assert not {r["question"] for r in documents["complexity"]["records"]} & {"h01", "h02"}


def test_storage_counts_every_table(documents):
    (record,) = documents["storage"]["records"]
    (layer,) = record["layers"]
    assert record["file_bytes"] > 0
    assert layer == {"layer": None, "tables": 11, "rows": layer["rows"]} and layer["rows"] > 0
    # Bench rebuilt the model several times: the raw file carries free blocks, the compact
    # size does not.
    assert record["free_blocks"] > 0
    assert record["file_bytes"] < record["raw_file_bytes"]


def test_timing_process_sees_only_the_model_file(documents, bench_paths):
    job = {
        "database": str(bench_paths.database("kimball")),
        **query_time.SETTINGS,
        "timed_runs": 1,
        "queries": [{"key": 0, "sql": "select count(*) from fct_sales_line"}],
    }
    assert query_time.run_child(job)["databases"] == ["kimball"]


def test_a_wrong_answer_is_not_timed(documents, bench_paths):
    verdicts = verify(bench_paths, "kimball", "q01")
    wrong = [dataclasses.replace(v, comparison=Comparison(ok=False)) for v in verdicts]
    (record,) = query_time.time_model("kimball", wrong, bench_paths)
    assert record["status"].startswith("skipped")
    assert record["median_ms"] is None


def test_timing_process_draws_no_progress_bar(tmp_path):
    database = tmp_path / "model.duckdb"
    duckdb.connect(str(database)).close()
    job = {
        "database": str(database),
        **query_time.SETTINGS,
        "timed_runs": 1,
        "queries": [{"key": 0, "sql": "select 1 where not current_setting('enable_progress_bar')"}],
    }
    # A long query would otherwise print the bar into the JSON on stdout.
    assert query_time.run_child(job)["timings"]["0"]["rows"] == 1
