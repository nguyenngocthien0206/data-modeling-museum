"""The hidden questions (design 12.5), per question, model and layer.

`answerable` says whether the frozen model has an answer file for the layer, `ok` whether
that answer matches the reference. Where a layer cannot answer, `overlay` names the hidden
challenge whose solution adds the answer (and the model change it needs); its correctness
and diff come from `museum challenge run`. The complexity counts are those of the frozen
answer, or of the overlay's answer when there is none.
"""

from __future__ import annotations

from dataclasses import asdict, fields
from pathlib import Path

from museum.challenges.spec import CHALLENGES_DIR, load_challenge
from museum.metrics.sql_complexity import Complexity, measure
from museum.questions import Question, discover_hidden
from museum.questions.runner import ANSWER_FILE, verify
from museum.warehouse import Paths

LAYERS = {
    "3nf": ("core", "mart"),
    "kimball": (None,),
    "data_vault": ("core", "mart"),
    "obt": ("core", "mart"),
}


def overlay_answers(question: Question, root: Path = CHALLENGES_DIR) -> dict[tuple, tuple]:
    """(model, layer) to (challenge id, answer file) for every hidden challenge's answer."""
    found = {}
    for folder in sorted(p for p in root.iterdir() if (p / "challenge.yaml").exists()):
        challenge = load_challenge(folder)
        if challenge.group != "hidden" or question.id not in challenge.hidden:
            continue
        for model in challenge.models:
            answers = challenge.solution(model) / "questions" / "hidden" / question.folder.name
            for path in sorted(answers.glob("*.sql")):
                match = ANSWER_FILE.match(path.name)
                if match:
                    found[(match["model"], match["layer"])] = (challenge.id, path)
    return found


def measure_hidden(paths: Paths, models: list[str]) -> list[dict]:
    questions = discover_hidden()
    verdicts = {
        (v.question.id, v.answer.model, v.answer.layer): v
        for model in models
        for v in verify(paths, model, questions=questions)
    }
    empty = {f.name: None for f in fields(Complexity)}
    records = []
    for question in questions:
        overlays = overlay_answers(question)
        for model in models:
            for layer in LAYERS[model]:
                verdict = verdicts.get((question.id, model, layer))
                overlay = overlays.get((model, layer))
                path = verdict.answer.path if verdict else overlay[1] if overlay else None
                counts = asdict(measure(path.read_text(encoding="utf-8"))) if path else empty
                records.append(
                    {
                        "question": question.id,
                        "model": model,
                        "layer": layer,
                        "answerable": verdict is not None,
                        "ok": verdict.comparison.ok if verdict else None,
                        "problems": verdict.comparison.problems[:10] if verdict else [],
                        "overlay": overlay[0] if overlay else None,
                        **counts,
                    }
                )
    return records
