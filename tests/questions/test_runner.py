"""Running answers against a model's own file, and the verify command."""

import shutil

import pytest

from museum.cli import main
from museum.questions import QUESTIONS_DIR, load_question
from museum.questions.runner import OutsideModel, answers, run_answer, verify


def test_answer_files_are_discovered():
    question = load_question(QUESTIONS_DIR / "q01_weekly_store_revenue")
    assert [a.label for a in answers(question)] == [
        "3nf core",
        "3nf mart",
        "data_vault core",
        "data_vault mart",
        "kimball",
        "obt core",
        "obt mart",
    ]


def test_kimball_answers_match_the_reference(small_kimball):
    verdicts = verify(small_kimball, model="kimball")
    assert sorted(v.question.id for v in verdicts) == [f"q{i:02d}" for i in range(1, 11)]
    for verdict in verdicts:
        assert verdict.comparison.ok, verdict.comparison.report()


def test_3nf_answers_match_the_reference_on_both_layers(small_3nf):
    verdicts = verify(small_3nf, model="3nf")
    assert len(verdicts) == 20
    assert {v.answer.layer for v in verdicts} == {"core", "mart"}
    for verdict in verdicts:
        assert verdict.comparison.ok, f"{verdict.answer.label}: {verdict.comparison.report()}"


def test_data_vault_answers_match_the_reference_on_both_layers(small_data_vault):
    verdicts = verify(small_data_vault, model="data_vault")
    assert len(verdicts) == 20
    for verdict in verdicts:
        assert verdict.comparison.ok, f"{verdict.answer.label}: {verdict.comparison.report()}"


def test_obt_answers_match_the_reference_on_both_layers(small_obt):
    verdicts = verify(small_obt, model="obt")
    assert len(verdicts) == 20
    for verdict in verdicts:
        assert verdict.comparison.ok, f"{verdict.answer.label}: {verdict.comparison.report()}"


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
        run_answer(next(a for a in answers(question) if a.model == "kimball"), small_kimball)


def test_verify_command(
    small_kimball, small_3nf, small_data_vault, small_obt, small_data_dir, capsys
):
    """All four models, every question, every layer."""
    assert main(["verify", "--scale", "small", "--data-dir", str(small_data_dir)]) == 0
    out = capsys.readouterr().out
    assert "q01 | pass | pass | pass | pass | pass | pass | pass" in out
    assert "70 of 70 answers match the reference" in out
