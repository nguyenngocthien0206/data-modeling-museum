"""`museum report` on fixture JSON: markdown snapshots, charts, and no combined score.

The fixtures hold two models (Kimball with one layer, 3NF with core and mart), one wrong
answer and one model that was not compiled. The challenge fixtures hold one challenge of each
group, a challenge with only one model's solution and a wrong new answer. To accept an
intended change in the markdown, run `MUSEUM_UPDATE_SNAPSHOTS=1 uv run pytest tests/report`
and review the diff.
"""

import json
import os
import re
import shutil
from pathlib import Path

import pytest

from museum.report import read_challenges, report

HERE = Path(__file__).parent
FIXTURES = HERE / "fixtures"
SNAPSHOTS = HERE / "snapshots"
AXES = ("correctness", "consumption", "production", "evolution", "governance", "hidden")
CHARTS = ("complexity_joins.png", "query_time.png", "build_time.png", "storage.png")


@pytest.fixture(scope="module")
def rendered(tmp_path_factory) -> Path:
    out = tmp_path_factory.mktemp("report")
    for path in FIXTURES.glob("*.json"):
        shutil.copy(path, out / path.name)
    report(out, challenges_dir=FIXTURES / "challenges")
    return out


@pytest.mark.parametrize("axis", AXES)
def test_markdown_matches_the_snapshot(rendered, axis):
    actual = (rendered / f"{axis}.md").read_text(encoding="utf-8")
    snapshot = SNAPSHOTS / f"{axis}.md"
    if os.environ.get("MUSEUM_UPDATE_SNAPSHOTS"):
        SNAPSHOTS.mkdir(exist_ok=True)
        snapshot.write_text(actual, encoding="utf-8", newline="\n")
    assert actual == snapshot.read_text(encoding="utf-8")


def test_every_chart_is_drawn(rendered):
    for name in CHARTS:
        assert (rendered / name).read_bytes()[:8] == b"\x89PNG\r\n\x1a\n", name


def test_a_wrong_answer_shows_as_failed_and_untimed(rendered):
    assert "FAIL" in (rendered / "correctness.md").read_text(encoding="utf-8")
    assert "not timed (wrong answer)" in (rendered / "consumption.md").read_text(encoding="utf-8")


def test_no_output_has_a_combined_score(rendered):
    combined = re.compile(r"\b(score|overall|total|winner|weighted)\b", re.IGNORECASE)
    for axis in AXES:
        for line in (rendered / f"{axis}.md").read_text(encoding="utf-8").splitlines():
            if line.startswith(("|", "#")):
                assert not combined.search(line), line
    for path in FIXTURES.glob("*.json"):
        for record in json.loads(path.read_text(encoding="utf-8"))["records"]:
            assert not any(combined.search(key) for key in record), record


def test_hidden_questions_show_the_needed_change_apart(rendered):
    text = (rendered / "hidden.md").read_text(encoding="utf-8")
    assert "change: hidden_h01" in text
    assert "3 (after the change)" in text
    assert "no answer" in text
    assert "- h02 kimball: missing row" in text


def test_challenges_show_each_group_and_every_wrong_answer(rendered):
    text = (rendered / "evolution.md").read_text(encoding="utf-8")
    for title in ("## Business changes", "## Extensions", "## Changes for hidden questions"):
        assert title in text
    assert "| n1_change | 1, 1, 0 | 0, 2, 0 |" in text
    assert "2 of 2 correct, 1 rewritten" in text
    assert "| hidden_h01 | 1 of 1 correct |  |" in text  # Kimball has no solution: empty cell
    assert "- n2_source 3nf, x01 mart: 2 rows missing" in text
    assert "| n2_source x01 | 6 / 70 | 2 / 31 | 2 / 30 |" in text
    assert "g1_erasure" not in text


def test_erasure_shows_what_is_left_after_each_step(rendered):
    text = (rendered / "governance.md").read_text(encoding="utf-8")
    assert "120 personal values to erase; 4 more are shared" in text
    assert "| kimball | 1 | 80 | 1 | 6.0 | 40 | 0 | none | 2.5 | 2 of 2 correct |" in text
    assert "| 3nf | rebuild | dbt | 9.0 | 80 | 0 | 60 |" in text


def test_without_challenge_results_there_is_no_evolution_page(tmp_path):
    for path in FIXTURES.glob("*.json"):
        shutil.copy(path, tmp_path / path.name)
    written = {p.name for p in report(tmp_path, challenges_dir=tmp_path / "none", charts=False)}
    assert "evolution.md" not in written and "governance.md" not in written


def test_an_old_challenge_result_is_refused(tmp_path):
    old = json.loads((FIXTURES / "challenges" / "n1_change" / "kimball.json").read_text())
    (tmp_path / "n1_change").mkdir()
    (tmp_path / "n1_change" / "kimball.json").write_text(json.dumps({**old, "result_version": 1}))
    with pytest.raises(ValueError, match="run the challenge again"):
        read_challenges(tmp_path)
