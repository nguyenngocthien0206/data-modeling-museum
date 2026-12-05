"""`museum report` on fixture JSON: markdown snapshots, charts, and no combined score.

The fixtures hold two models (Kimball with one layer, 3NF with core and mart), one wrong
answer and one model that was not compiled. To accept an intended change in the
markdown, run `MUSEUM_UPDATE_SNAPSHOTS=1 uv run pytest tests/report` and review the diff.
"""

import json
import os
import re
import shutil
from pathlib import Path

import pytest

from museum.report import report

HERE = Path(__file__).parent
FIXTURES = HERE / "fixtures"
SNAPSHOTS = HERE / "snapshots"
AXES = ("correctness", "consumption", "production", "hidden")
CHARTS = ("complexity_joins.png", "query_time.png", "build_time.png", "storage.png")


@pytest.fixture(scope="module")
def rendered(tmp_path_factory) -> Path:
    out = tmp_path_factory.mktemp("report")
    for path in FIXTURES.glob("*.json"):
        shutil.copy(path, out / path.name)
    report(out)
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
