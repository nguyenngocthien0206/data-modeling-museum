"""The hidden challenges: the OBT changes that let it answer H01, H02 and H03."""

import json

import pytest

from museum.cli import main

CHALLENGES = {"hidden_h01": "h01", "hidden_h02": "h02", "hidden_h03": "h03"}


@pytest.fixture(scope="module")
def results(small_obt, small_data_dir):
    found = {}
    for challenge in CHALLENGES:
        assert main(["challenge", "run", challenge, "--data-dir", str(small_data_dir)]) == 0
        path = small_data_dir / "small" / "challenges" / challenge / "obt.json"
        found[challenge] = json.loads(path.read_text(encoding="utf-8"))
    return found


def test_the_hidden_answers_are_added_and_correct(results):
    for challenge, qid in CHALLENGES.items():
        mine = [r for r in results[challenge]["regression"] if r["question"] == qid]
        assert mine and all(r["ok"] and r["new"] for r in mine), challenge
        assert all(r["complexity"]["lines"] > 0 for r in mine), challenge
        # Each answer file the solution adds is reported as its own.
        added = {r["layer"] for r in mine if r["answer_overridden"]}
        assert added == ({"core", "mart"} if qid == "h01" else {"mart"}), challenge


def test_every_main_answer_stays_correct(results):
    for challenge, record in results.items():
        main_answers = [r for r in record["regression"] if r["question"].startswith("q")]
        assert len(main_answers) == 20, challenge
        assert all(r["ok"] and not r["answer_overridden"] for r in main_answers), challenge
        assert all(r["complexity"] is None for r in main_answers), challenge


def test_no_data_is_added_and_every_change_is_additive(results):
    for challenge, record in results.items():
        assert record["extracts_added"] == 0, challenge
        assert record["erasure"] is None, challenge
        assert record["diff"]["lines_removed"] == 0, challenge
        assert record["diff"]["question_files_touched"] >= 1, challenge
