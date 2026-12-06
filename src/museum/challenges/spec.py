"""A challenge lives in `challenges/<id>/` (design 10.1).

challenge.yaml     what changes, the home-turf claims, new and regression questions
data.py            `extend(landing, seed, scale)`: new extracts after the base period;
                   a governance challenge may add `personal_values` and `purge` (run.py).
                   Optional: without it (and without `data` in challenge.yaml) the
                   challenge adds no data, as a hidden question's change does
questions/         new questions, each with question.yaml, oracle.sql, <model>.sql
solutions/<model>/ overlay (models/, macros/, tests/, questions/), deleted.txt,
                   procedure.yaml (the operational steps, and optionally the
                   `measured_tables` whose storage is reported), notes.md

challenge.yaml may set `incremental_days`: after the procedure, the last days are replayed
one daily load at a time, as `museum bench` does for the base models.

A `hidden` challenge (design 12.5) changes a model so it can answer hidden questions. It lists
them under `hidden`; the solution adds their answer files under `questions/hidden/`, and the
runner checks them from the workspace, next to the main questions.
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path

import yaml

from museum.questions import Question, load_question

CHALLENGES_DIR = Path(__file__).resolve().parents[3] / "challenges"
GROUPS = ("business_change", "extension", "governance", "hidden")
REQUIRED = ("id", "group", "title", "description", "home_turf", "questions")
STEP_KINDS = ("dbt", "sql")


class ChallengeError(ValueError):
    """A challenge folder is incomplete or inconsistent."""


@dataclass(frozen=True)
class Step:
    name: str
    kind: str  # dbt: arguments for dbt; sql: a file in the solution folder, run on the model
    value: str


@dataclass(frozen=True)
class Challenge:
    id: str
    group: str
    title: str
    description: str
    home_turf: tuple[dict, ...]
    seed: int
    questions: tuple[Question, ...]
    regression: tuple[str, ...] | None  # main question ids; None means every main question
    folder: Path
    incremental_days: int = 0
    hidden: tuple[str, ...] = ()  # hidden question ids the solutions answer

    @property
    def has_data(self) -> bool:
        return (self.folder / "data.py").exists()

    def solution(self, model: str) -> Path:
        return self.folder / "solutions" / model

    @property
    def shared(self) -> Path | None:
        """An overlay every model needs alike (for example staging); None if there is none."""
        folder = self.folder / "shared"
        return folder if folder.is_dir() else None

    @property
    def models(self) -> list[str]:
        root = self.folder / "solutions"
        return sorted(p.name for p in root.iterdir() if p.is_dir()) if root.is_dir() else []

    def _procedure_file(self, model: str) -> dict:
        path = self.solution(model) / "procedure.yaml"
        if not path.exists():
            raise ChallengeError(f"{self.id}: {model} has no procedure.yaml")
        return yaml.safe_load(path.read_text(encoding="utf-8")) or {}

    def measured_tables(self, model: str) -> list[str]:
        """Tables of the model whose storage the result reports (none by default)."""
        return [str(t) for t in self._procedure_file(model).get("measured_tables", [])]

    def procedure(self, model: str) -> list[Step]:
        raw = self._procedure_file(model)
        steps = []
        for i, item in enumerate(raw.get("steps", []), start=1):
            kinds = [k for k in STEP_KINDS if k in item]
            if "name" not in item or len(kinds) != 1:
                raise ChallengeError(
                    f"{self.id}: {model} step {i} needs a name and exactly one of {STEP_KINDS}"
                )
            steps.append(Step(str(item["name"]), kinds[0], str(item[kinds[0]])))
        if not steps:
            raise ChallengeError(f"{self.id}: {model} procedure.yaml has no steps")
        return steps


def load_challenge(folder: Path) -> Challenge:
    spec_path = folder / "challenge.yaml"
    if not spec_path.exists():
        raise ChallengeError(f"{folder.name}: missing challenge.yaml")
    raw = yaml.safe_load(spec_path.read_text(encoding="utf-8")) or {}
    missing = [key for key in REQUIRED if key not in raw]
    if missing:
        raise ChallengeError(f"{folder.name}: challenge.yaml is missing {missing}")
    if raw["id"] != folder.name:
        raise ChallengeError(f"{folder.name}: id {raw['id']!r} must equal the folder name")
    if raw["group"] not in GROUPS:
        raise ChallengeError(f"{folder.name}: group must be one of {GROUPS}")
    if ("data" in raw) != (folder / "data.py").exists():
        raise ChallengeError(f"{folder.name}: `data` in challenge.yaml and data.py go together")
    hidden = tuple(str(q) for q in raw.get("hidden", []))
    if hidden and raw["group"] != "hidden":
        raise ChallengeError(f"{folder.name}: only a hidden challenge lists hidden questions")
    questions = []
    for qid in raw["questions"]:
        matches = sorted((folder / "questions").glob(f"{qid}_*"))
        if len(matches) != 1:
            raise ChallengeError(f"{folder.name}: question {qid!r} needs exactly one folder")
        questions.append(load_question(matches[0]))
    regression = raw.get("regression", "all")
    return Challenge(
        id=str(raw["id"]),
        group=str(raw["group"]),
        title=str(raw["title"]),
        description=str(raw["description"]).strip(),
        home_turf=tuple(raw["home_turf"]),
        seed=int(raw["data"]["seed"]) if "data" in raw else 0,
        questions=tuple(questions),
        regression=None if regression == "all" else tuple(str(q) for q in regression),
        folder=folder,
        incremental_days=int(raw.get("incremental_days", 0)),
        hidden=hidden,
    )


def all_challenges(root: Path = CHALLENGES_DIR) -> list[Challenge]:
    """Every challenge, by id; folders starting with `_` (the example) are left out."""
    folders = sorted(p for p in root.iterdir() if (p / "challenge.yaml").exists())
    return [load_challenge(f) for f in folders if not f.name.startswith("_")]


def find(challenge_id: str, root: Path = CHALLENGES_DIR) -> Challenge:
    folder = root / challenge_id
    if not folder.is_dir():
        raise ChallengeError(f"no challenge {challenge_id!r} in {root}")
    return load_challenge(folder)
