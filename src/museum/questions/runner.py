"""Run a model's answer to a question and check it against the reference answer.

An answer file is `<model>.sql` (Kimball, whose core and presentation are the same) or
`<model>__<layer>.sql`. It runs against that model's DuckDB file opened read-only with
nothing else attached, so it can only see that model's tables (ADR-0005).
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from pathlib import Path

import duckdb

from museum.oracle import run_oracle
from museum.questions.compare import Comparison, Result, compare
from museum.questions.spec import Question, discover
from museum.warehouse import Paths

ANSWER_FILE = re.compile(r"^(?P<model>3nf|kimball|data_vault|obt)(?:__(?P<layer>core|mart))?\.sql$")


class OutsideModel(RuntimeError):
    """An answer read a table that does not exist in its model's file."""


@dataclass(frozen=True)
class Answer:
    question: Question
    model: str
    layer: str | None
    path: Path

    @property
    def label(self) -> str:
        return self.model if self.layer is None else f"{self.model} {self.layer}"


@dataclass(frozen=True)
class Verdict:
    question: Question
    answer: Answer
    comparison: Comparison


def answers(question: Question) -> list[Answer]:
    found = []
    for path in sorted(question.folder.glob("*.sql")):
        match = ANSWER_FILE.match(path.name)
        if match:
            found.append(Answer(question, match["model"], match["layer"], path))
    return found


def run_answer(answer: Answer, paths: Paths) -> Result:
    database = paths.database(answer.model)
    if not database.exists():
        raise FileNotFoundError(f"{database} does not exist; run `museum build` first")
    sql = answer.path.read_text(encoding="utf-8")
    with duckdb.connect(str(database), read_only=True) as con:
        try:
            return Result.from_cursor(con.execute(sql))
        except duckdb.CatalogException as error:
            raise OutsideModel(
                f"{answer.question.id} {answer.label} reads something that is not in "
                f"{database.name}: {error}"
            ) from error


def verify(
    paths: Paths,
    model: str | None = None,
    question_id: str | None = None,
    questions: list[Question] | None = None,
) -> list[Verdict]:
    """Every answer of the given questions (default: the main questions) against its oracle."""
    verdicts = []
    for question in discover() if questions is None else questions:
        if question_id and question.id != question_id:
            continue
        selected = [a for a in answers(question) if model is None or a.model == model]
        if not selected:
            continue
        reference = run_oracle(question, paths.landing)
        for answer in selected:
            try:
                comparison = compare(
                    reference, run_answer(answer, paths), question.keys, question.ratio_decimals
                )
            except (OutsideModel, FileNotFoundError, duckdb.Error) as error:
                comparison = Comparison(ok=False, problems=[str(error)])
            verdicts.append(Verdict(question, answer, comparison))
    return verdicts


def render(verdicts: list[Verdict]) -> str:
    """A pass/fail matrix: one row per question, one column per model and layer."""
    labels = sorted({v.answer.label for v in verdicts})
    questions = sorted({v.question.id for v in verdicts})
    cell = {(v.question.id, v.answer.label): v.comparison.ok for v in verdicts}
    header = ["question", *labels]
    lines = [" | ".join(header), " | ".join("---" for _ in header)]
    for qid in questions:
        marks = [
            "" if (qid, label) not in cell else ("pass" if cell[(qid, label)] else "FAIL")
            for label in labels
        ]
        lines.append(" | ".join([qid, *marks]))
    for v in verdicts:
        if not v.comparison.ok:
            lines.append(f"\n{v.question.id} {v.answer.label}: {v.comparison.report()}")
    return "\n".join(lines)
