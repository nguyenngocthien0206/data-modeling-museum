"""Running answers against a model's own file, and the verify command."""

import shutil

import pytest

from museum.cli import main
from museum.questions import QUESTIONS_DIR, load_question
from museum.questions.runner import OutsideModel, answers, run_answer, verify


def test_answer_files_are_discovered():
    question = load_question(QUESTIONS_DIR / "q01_weekly_store_revenue")
    assert [a.label for a in answers(question)] == ["kimball"]


def test_kimball_answers_match_the_reference(small_kimball):
    verdicts = verify(small_kimball, model="kimball")
    assert sorted(v.question.id for v in verdicts) == [f"q{i:02d}" for i in range(1, 11)]
    for verdict in verdicts:
        assert verdict.comparison.ok, verdict.comparison.report()


def test_an_answer_cannot_read_outside_its_model(small_kimball, tmp_path):
    folder = tmp_path / "q98_outside"
    shutil.copytree(QUESTIONS_DIR / "q01_weekly_store_revenue", folder)
    (folder / "question.yaml").write_text(
        (folder / "question.yaml").read_text(encoding="utf-8").replace("id: q01", "id: q98"),
        encoding="utf-8",
    )
    (folder / "kimball.sql").write_text("select * from stg_customer", encoding="utf-8")
    question = load_question(folder)
    with pytest.raises(OutsideModel, match="kimball.duckdb"):
        run_answer(answers(question)[0], small_kimball)


def test_verify_command(small_kimball, small_data_dir, capsys):
    assert main(["verify", "--scale", "small", "--data-dir", str(small_data_dir)]) == 0
    out = capsys.readouterr().out
    assert "q01 | pass" in out and "q08 | pass" in out
