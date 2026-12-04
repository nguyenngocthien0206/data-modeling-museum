import json
from pathlib import Path

import pytest

from museum import fairness

PREDICTIONS = "docs/predictions.md"


@pytest.fixture
def repo(tmp_path: Path) -> Path:
    (tmp_path / "docs").mkdir()
    (tmp_path / PREDICTIONS).write_text("kimball wins Q01\n", encoding="utf-8")
    (tmp_path / "warehouse").mkdir()
    (tmp_path / "warehouse" / "dim.sql").write_text("select 1\n", encoding="utf-8")
    return tmp_path


def test_passes_when_nothing_is_locked(repo, capsys):
    assert fairness.check(repo) == 0
    assert "nothing is locked" in capsys.readouterr().out


def test_passes_while_locked_files_are_unchanged(repo):
    assert fairness.lock("predictions", [PREDICTIONS], repo) == 0
    (repo / "README.md").write_text("other files may change\n", encoding="utf-8")
    assert fairness.check(repo) == 0


def test_fails_when_a_locked_file_changes(repo, capsys):
    fairness.lock("predictions", [PREDICTIONS], repo)
    (repo / PREDICTIONS).write_text("obt wins Q01\n", encoding="utf-8")
    assert fairness.check(repo) == 1
    assert f"{PREDICTIONS} was changed" in capsys.readouterr().err


def test_line_endings_do_not_matter(repo):
    fairness.lock("predictions", [PREDICTIONS], repo)
    (repo / PREDICTIONS).write_bytes(b"kimball wins Q01\r\n")
    assert fairness.check(repo) == 0


def test_folder_lock_catches_added_and_removed_files(repo, capsys):
    fairness.lock("models-frozen", ["warehouse"], repo)
    (repo / "warehouse" / "new_model.sql").write_text("select 2\n", encoding="utf-8")
    (repo / "warehouse" / "dim.sql").unlink()
    assert fairness.check(repo) == 1
    err = capsys.readouterr().err
    assert "warehouse/new_model.sql was added" in err
    assert "warehouse/dim.sql was removed" in err


def test_relocking_needs_update_flag(repo):
    fairness.lock("predictions", [PREDICTIONS], repo)
    (repo / PREDICTIONS).write_text("changed during review\n", encoding="utf-8")
    assert fairness.lock("predictions", [PREDICTIONS], repo) == 1
    assert fairness.lock("predictions", [PREDICTIONS], repo, update=True) == 0
    assert fairness.check(repo) == 0


def test_lock_file_is_readable_json(repo):
    fairness.lock("predictions", [PREDICTIONS], repo)
    locks = json.loads((repo / fairness.LOCK_FILE).read_text(encoding="utf-8"))
    assert locks["predictions"]["paths"] == [PREDICTIONS]
    assert set(locks["predictions"]["files"]) == {PREDICTIONS}


def test_cli(repo):
    assert fairness.main(["--repo", str(repo), "lock", "predictions", PREDICTIONS]) == 0
    assert fairness.main(["--repo", str(repo), "check"]) == 0


def test_models_frozen_lock_still_allows_challenges_and_hidden_questions(repo, capsys):
    """The freeze covers models, macros and main questions; overlays live elsewhere."""
    files = {
        "warehouse/models/kimball/dim_a.sql": "select 1\n",
        "warehouse/macros/kimball/m.sql": "{% macro m() %}1{% endmacro %}\n",
        "questions/q01_x/kimball.sql": "select 1\n",
        "challenges/c1/solutions/kimball/models/kimball/dim_a.sql": "select 2\n",
    }
    for name, text in files.items():
        (repo / name).parent.mkdir(parents=True, exist_ok=True)
        (repo / name).write_text(text, encoding="utf-8")
    frozen = ["warehouse/models", "warehouse/macros", "questions/q01_x"]
    assert fairness.lock("models-frozen", frozen, repo) == 0

    (repo / "challenges/c1/solutions/kimball/models/kimball/dim_a.sql").write_text(
        "select 3\n", encoding="utf-8"
    )
    (repo / "questions/hidden/h01_y").mkdir(parents=True)
    (repo / "questions/hidden/h01_y/kimball.sql").write_text("select 4\n", encoding="utf-8")
    assert fairness.check(repo) == 0

    (repo / "questions/q01_x/kimball.sql").write_text("select 5\n", encoding="utf-8")
    assert fairness.check(repo) == 1
    assert "questions/q01_x/kimball.sql was changed" in capsys.readouterr().err


def test_the_repository_models_are_frozen():
    repo = Path(fairness.__file__).resolve().parents[2]
    frozen = fairness.read_locks(repo)["models-frozen"]
    main_questions = sorted(p.name for p in (repo / "questions").glob("q[0-9]*_*"))
    assert frozen["paths"] == [
        "warehouse/models",
        "warehouse/macros",
        *(f"questions/{name}" for name in main_questions),
    ]
    assert len(main_questions) == 10
    assert fairness.check(repo) == 0
