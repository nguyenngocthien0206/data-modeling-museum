"""Every checklist row is reviewed before the freeze (design 12.1)."""

import re
from pathlib import Path

import pytest

CHECKLISTS = Path(__file__).resolve().parents[1] / "docs" / "checklists"
ROW = re.compile(r"^\| (?P<id>[A-Z]+\d+) \|(?P<rest>.*)\|$")
STATUSES = {"done", "deviation", "n/a"}


@pytest.mark.parametrize("model", ["3nf", "kimball", "data_vault", "obt"])
def test_every_row_has_a_status_and_every_exception_a_reason(model):
    rows = []
    for line in (CHECKLISTS / f"{model}.md").read_text(encoding="utf-8").splitlines():
        match = ROW.match(line)
        if match:
            cells = [cell.strip() for cell in match["rest"].split(" | ")]
            status, notes = cells[-2], cells[-1]
            rows.append((match["id"], status, notes))
    assert rows, f"no rows found in {model}.md"
    for row_id, status, notes in rows:
        assert status in STATUSES, f"{model} {row_id}: status {status!r}"
        if status != "done":
            assert notes, f"{model} {row_id}: a {status} needs a reason"
