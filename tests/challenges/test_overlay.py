"""Diff metrics on a known overlay: added, changed and deleted files, lines and share."""

from pathlib import Path

from museum.challenges import overlay


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def make(tmp_path: Path) -> tuple[Path, Path]:
    base, solution = tmp_path / "repo", tmp_path / "solution"
    write(base / "warehouse/models/kimball/dim_a.sql", "select\n    1 as id,\n    2 as b\n")
    write(base / "warehouse/models/kimball/dim_old.sql", "select 1\nfrom x\nwhere y\n")
    write(base / "warehouse/models/kimball/unchanged.sql", "select 3\n")
    write(base / "questions/q01_x/kimball.sql", "select 1\n")
    # One line changed and two added in dim_a; a new model and yml; dim_old deleted; an
    # identical copy of unchanged.sql (not a change); one main question answer overridden.
    write(
        solution / "models/kimball/dim_a.sql",
        "select\n    1 as id,\n    3 as b,\n    4 as c,\n    5 as d\n",
    )
    write(solution / "models/kimball/dim_new.sql", "select 1\nfrom y\n")
    write(solution / "models/kimball/_new.yml", "version: 2\n")
    write(solution / "models/kimball/unchanged.sql", "select 3\n")
    write(solution / "questions/q01_x/kimball.sql", "select 2\n")
    write(solution / "deleted.txt", "# removed\nmodels/kimball/dim_old.sql\n")
    write(solution / "procedure.yaml", "steps: []\n")
    return base, solution


def test_changes_by_kind(tmp_path):
    base, solution = make(tmp_path)
    found = {c.path: c for c in overlay.changes(solution, base)}
    assert found["warehouse/models/kimball/dim_a.sql"].kind == "changed"
    assert found["warehouse/models/kimball/dim_new.sql"].kind == "added"
    assert found["warehouse/models/kimball/dim_old.sql"].kind == "deleted"
    assert "warehouse/models/kimball/unchanged.sql" not in found


def test_metrics_on_a_known_overlay(tmp_path):
    base, solution = make(tmp_path)
    metrics = overlay.metrics(overlay.changes(solution, base))
    assert metrics.as_dict() == {
        "files_added": 2,
        "files_changed": 2,
        "files_deleted": 1,
        "dbt_models_touched": 3,
        "question_files_touched": 1,
        # dim_a: 1 line replaced (+1 -1), 2 added; dim_new +2; _new.yml +1;
        # the question +1 -1; dim_old -3.
        "lines_added": 7,
        "lines_removed": 5,
        "additive_share": round(7 / 12, 4),
    }


def test_apply_writes_and_deletes_in_the_workspace_only(tmp_path):
    base, solution = make(tmp_path)
    workspace = tmp_path / "workspace"
    for path in base.rglob("*"):
        if path.is_file():
            write(workspace / path.relative_to(base), path.read_text(encoding="utf-8"))
    overlay.apply(solution, workspace)
    assert (workspace / "warehouse/models/kimball/dim_new.sql").exists()
    assert not (workspace / "warehouse/models/kimball/dim_old.sql").exists()
    assert (workspace / "questions/q01_x/kimball.sql").read_text(encoding="utf-8") == "select 2\n"
    assert (base / "warehouse/models/kimball/dim_old.sql").exists()


def test_unified_diff_is_readable(tmp_path):
    base, solution = make(tmp_path)
    text = overlay.unified_diff(solution, base)
    assert "--- a/warehouse/models/kimball/dim_a.sql" in text
    assert "+    4 as c,\n" in text
    assert "-    2 as b\n" in text
    assert "+++ b/warehouse/models/kimball/dim_new.sql" in text
