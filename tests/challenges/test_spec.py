"""Loading and validating challenge folders."""

import pytest

from museum.challenges import ChallengeError, find, load_challenge

VALID = """id: c_test
group: extension
title: t
description: d
home_turf: []
data: {seed: 1}
questions: []
"""


def make(tmp_path, spec=VALID, data=True):
    folder = tmp_path / "c_test"
    folder.mkdir()
    (folder / "challenge.yaml").write_text(spec, encoding="utf-8")
    if data:
        (folder / "data.py").write_text("def extend(landing, seed):\n    pass\n", encoding="utf-8")
    return folder


def test_the_example_challenge_loads():
    challenge = find("_example")
    assert challenge.models == ["kimball"]
    assert [q.id for q in challenge.questions] == ["x01"]
    assert challenge.regression is None
    assert [s.kind for s in challenge.procedure("kimball")] == ["dbt", "dbt"]
    assert challenge.incremental_days == 1
    assert challenge.measured_tables("kimball") == ["dim_product"]


@pytest.mark.parametrize(
    ("spec", "data", "message"),
    [
        (VALID.replace("group: extension\n", ""), True, "missing"),
        (VALID.replace("extension", "refactoring"), True, "group"),
        (VALID.replace("id: c_test", "id: other"), True, "folder name"),
        (VALID, False, "data.py"),
        (VALID.replace("questions: []", "questions: [x99]"), True, "x99"),
        (VALID.replace("data: {seed: 1}\n", ""), True, "go together"),
        (VALID + "hidden: [h01]\n", True, "only a hidden challenge"),
    ],
)
def test_problems_are_reported(tmp_path, spec, data, message):
    with pytest.raises(ChallengeError, match=message):
        load_challenge(make(tmp_path, spec, data))


def test_a_hidden_challenge_adds_no_data():
    challenge = find("hidden_h01")
    assert challenge.group == "hidden"
    assert challenge.hidden == ("h01",)
    assert not challenge.has_data and challenge.seed == 0
    assert challenge.models == ["obt"]


def test_procedure_steps_need_a_name_and_one_kind(tmp_path):
    folder = make(tmp_path)
    solution = folder / "solutions" / "kimball"
    solution.mkdir(parents=True)
    (solution / "procedure.yaml").write_text(
        "steps:\n  - name: both\n    dbt: run\n    sql: x.sql\n", encoding="utf-8"
    )
    with pytest.raises(ChallengeError, match="exactly one"):
        load_challenge(folder).procedure("kimball")


def test_unknown_challenge():
    with pytest.raises(ChallengeError, match="no challenge"):
        find("n9_nothing")
