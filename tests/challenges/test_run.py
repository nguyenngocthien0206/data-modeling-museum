"""`museum challenge run _example --model kimball` end to end on the small profile."""

import json

import duckdb
import pytest

from museum.challenges import find
from museum.challenges.run import REPO, extend_landing, link_tree, run
from museum.challenges.spec import ChallengeError
from museum.cli import main


def fingerprint(*folders, output):
    """Size and modification time of every file, to prove nothing was written."""
    return {
        str(path): (path.stat().st_size, path.stat().st_mtime_ns)
        for folder in folders
        for path in folder.rglob("*")
        if path.is_file() and ".dbt" not in path.parts and output not in path.parents
    }


@pytest.fixture(scope="module")
def result(small_kimball, small_data_dir):
    watched = (
        REPO / "warehouse",
        REPO / "questions",
        REPO / "challenges",
        small_data_dir / "small",
    )
    output = small_data_dir / "small" / "challenges"
    before = fingerprint(*watched, output=output)
    argv = ["challenge", "run", "_example", "--model", "kimball", "--data-dir", str(small_data_dir)]
    assert main(argv) == 0
    after = fingerprint(*watched, output=output)
    path = small_data_dir / "small" / "challenges" / "_example" / "kimball.json"
    return json.loads(path.read_text(encoding="utf-8")), before, after


def test_the_run_never_touches_files_outside_its_workspace(result):
    _, before, after = result
    assert after == before


def test_result_has_diff_metrics(result):
    record, _, _ = result
    assert record["diff"] == {
        "files_added": 0,
        "files_changed": 1,
        "files_deleted": 0,
        "dbt_models_touched": 1,
        "question_files_touched": 0,
        "lines_added": 5,
        "lines_removed": 0,
        "additive_share": 1.0,
    }
    assert record["extracts_added"] == 1


def test_result_times_every_procedure_step(result):
    record, _, _ = result
    steps = record["procedure"]
    assert [s["name"] for s in steps] == [
        "rebuild the product dimension with the new column",
        "daily load of the new extract",
    ]
    assert all(s["wall_seconds"] > 0 and s["nodes"] for s in steps)
    # The rebuilt dimension gained a column, so all its rows count as changed.
    assert steps[0]["rows_changed"] > 0
    assert "dim_product" in steps[0]["tables"]
    assert steps[0]["tables"]["dim_product"]["removed"] > 0
    assert steps[0]["rows_changed"] == sum(t["changed"] for t in steps[0]["tables"].values())
    # Not a governance challenge: nothing is scanned.
    assert "personal_data_left" not in steps[0] and record["erasure"] is None


def test_a_model_file_without_tables_is_not_built(small_staging, small_data_dir, tmp_path):
    """Building one model makes dbt create an empty file for the others; that is no base."""
    data_dir = tmp_path / "data"
    warehouse = data_dir / "small" / "warehouse"
    warehouse.mkdir(parents=True)
    staging = small_data_dir / "small" / "warehouse" / "staging.duckdb"
    (warehouse / "staging.duckdb").write_bytes(staging.read_bytes())
    duckdb.connect(str(warehouse / "kimball.duckdb")).close()
    with pytest.raises(ChallengeError, match="missing or empty"):
        run(find("_example"), "kimball", data_dir, "small")


def test_measured_tables_and_the_daily_replay_are_reported(result):
    record, _, _ = result
    storage = record["storage"]
    assert storage["compact_bytes"] > 0 and storage["rows"]["dim_product"] > 0
    (day,) = record["incremental"]  # the example replays one day
    assert day["kind"] == "incremental" and day["as_of"] and day["wall_seconds"] > 0
    assert day["rows_changed"] > 0  # the new extract gives one product a new price


def test_new_and_old_questions_are_checked_on_the_extended_data(result):
    record, _, _ = result
    by_id = {r["question"]: r for r in record["regression"]}
    assert set(by_id) == {"x01", *(f"q{i:02d}" for i in range(1, 11))}
    assert by_id["x01"]["new"] and not by_id["q01"]["new"]
    assert all(r["ok"] for r in record["regression"]), [
        r for r in record["regression"] if not r["ok"]
    ]
    assert not any(r["answer_overridden"] for r in record["regression"])


def test_example_data_only_adds_one_deterministic_extract(small_landing, tmp_path):
    challenge = find("_example")
    copies = []
    for name in ("one", "two"):
        landing = tmp_path / name
        link_tree(small_landing, landing)
        added = extend_landing(challenge, landing, "small")
        assert added == ["product/load_date=2025-07-01/part-example.parquet"]
        copies.append(landing / added[0])
    sql = "select * from read_parquet('{}')"
    rows = [duckdb.sql(sql.format(path.as_posix())).fetchall() for path in copies]
    assert rows[0] == rows[1] and len(rows[0]) == 1


def test_challenge_diff_prints_the_logical_diff(capsys):
    assert main(["challenge", "diff", "_example", "kimball"]) == 0
    out = capsys.readouterr().out
    assert out.startswith("--- a/warehouse/models/kimball/dim_product.sql")
    assert "+    end as price_band,\n" in out
