"""The hidden questions (design 12.5): their reference answers, and every layer's verdict."""

import json

import pytest

from museum.metrics.hidden import LAYERS, measure_hidden
from museum.oracle import run_oracle
from museum.questions import discover, discover_hidden

from ..helpers import scalar

# The layers that cannot answer from the frozen models; each has a hidden challenge.
NEEDS_A_CHANGE = {
    ("h01", "obt", "core"): "hidden_h01",
    ("h01", "obt", "mart"): "hidden_h01",
    ("h02", "obt", "mart"): "hidden_h02",
    ("h03", "obt", "mart"): "hidden_h03",
}


def oracle(landing, qid):
    (question,) = [q for q in discover_hidden() if q.id == qid]
    result = run_oracle(question, landing)
    return [dict(zip(result.columns, row, strict=True)) for row in result.rows]


def test_there_are_five_hidden_questions_apart_from_the_main_ones():
    assert [q.id for q in discover_hidden()] == [f"h{i:02d}" for i in range(1, 6)]
    assert not {q.id for q in discover()} & {q.id for q in discover_hidden()}


@pytest.mark.parametrize("question", discover_hidden(), ids=lambda q: q.id)
def test_every_oracle_returns_rows(small_landing, question):
    assert run_oracle(question, small_landing).rows


def test_h01_categories_add_up_to_net_revenue(small_landing, small_manifest, small):
    total = sum(r["net_revenue"] for r in oracle(small_landing, "h01"))
    expected = json.loads(small_manifest.read_text(encoding="utf-8"))["net_revenue"]["total"]
    lines = scalar(
        small,
        """select count(*) from order_line_final as l
           join sales_order_final as o using (order_id) where o.status = 'completed'""",
    )
    # Each line's share is rounded to 6 decimals, so the sum may move by half a unit each.
    assert abs(total - expected) <= lines * 0.0000005


def test_h02_counts_every_open_store_and_employee(small_landing, small):
    rows = oracle(small_landing, "h02")
    last = max(r["quarter_end"] for r in rows)
    mine = [r for r in rows if r["quarter_end"] == last]
    stores = scalar(
        small,
        f"""select count(*) from store_final where opened_on <= date '{last}'
            and (closed_on is null or closed_on > date '{last}')""",
    )
    employees = scalar(
        small,
        f"""select count(*) from employee_final where hired_on <= date '{last}'
            and (terminated_on is null or terminated_on > date '{last}')""",
    )
    assert sum(r["stores_open"] for r in mine) == stores
    assert sum(r["employees_employed"] for r in mine) == employees


def test_h03_shares_are_shares(small_landing):
    rows = oracle(small_landing, "h03")
    assert all(0 <= r["multi_store_share"] <= 1 for r in rows)
    assert any(r["multi_store_members"] > 0 for r in rows)


def test_h04_counts_every_completed_order_once(small_landing, small):
    rows = oracle(small_landing, "h04")
    completed = scalar(small, "select count(*) from sales_order_final where status = 'completed'")
    assert sum(r["completed_orders"] for r in rows) == completed
    assert {r["hour_of_day"] for r in rows} <= set(range(24))


def test_h05_shares_add_up_to_one(small_landing):
    rows = oracle(small_landing, "h05")
    assert abs(sum(r["share"] for r in rows) - 1) < 1e-9
    assert min(r["weeks_after"] for r in rows) == 0


def test_every_layer_answers_or_names_its_change(
    small_3nf, small_kimball, small_data_vault, small_obt
):
    records = measure_hidden(small_kimball, list(LAYERS))
    assert len(records) == 5 * 7
    for r in records:
        key = (r["question"], r["model"], r["layer"])
        if key in NEEDS_A_CHANGE:
            assert not r["answerable"] and r["overlay"] == NEEDS_A_CHANGE[key], key
            assert r["joins"] is not None, key  # counted on the overlay's answer
        else:
            assert r["answerable"] and r["ok"], (key, r["problems"])
            assert r["overlay"] is None, key
