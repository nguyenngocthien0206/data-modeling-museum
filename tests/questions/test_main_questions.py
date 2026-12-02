"""Sanity checks on the reference answers themselves, against the manifest and the landing.

These run on the small profile without any model: if a reference answer is wrong, every
model would be compared against a wrong number, so the oracles get their own tests.
"""

import json
from datetime import date

import pytest

from museum.oracle import run_oracle
from museum.questions import QUESTIONS_DIR, discover, load_question

from ..helpers import scalar


def oracle(landing, folder):
    result = run_oracle(load_question(QUESTIONS_DIR / folder), landing)
    return [dict(zip(result.columns, row, strict=True)) for row in result.rows]


def total_net(manifest_path) -> int:
    return json.loads(manifest_path.read_text(encoding="utf-8"))["net_revenue"]["total"]


def test_there_are_ten_main_questions():
    assert [q.id for q in discover()] == [f"q{i:02d}" for i in range(1, 11)]


@pytest.mark.parametrize("question", discover(), ids=lambda q: q.id)
def test_every_oracle_returns_rows(small_landing, question):
    assert run_oracle(question, small_landing).rows


@pytest.mark.parametrize("folder", ["q02_revenue_by_tier", "q05_revenue_by_home_province"])
def test_as_was_and_as_is_both_add_up_and_differ(small_landing, small_manifest, folder):
    rows = oracle(small_landing, folder)
    group = "tier_code" if "tier" in folder else "province_code"
    views = {}
    for perspective in ("at_order", "current"):
        mine = {r[group]: r["net_revenue"] for r in rows if r["perspective"] == perspective}
        assert sum(mine.values()) == total_net(small_manifest), perspective
        views[perspective] = mine
    assert views["at_order"] != views["current"]


def test_q03_check_row_is_the_truth_and_naive_sums_double_count(small_landing, small):
    rows = {r["promotion_id"]: r for r in oracle(small_landing, "q03_promotion_effectiveness")}
    check = rows.pop(-1)
    truth = small.execute(
        """
        select count(distinct p.order_id), sum(p.discount_amount)
        from order_promotion_final as p
        join sales_order_final as o using (order_id)
        where o.status = 'completed'"""
    ).fetchone()
    assert (check["orders_applied"], check["total_discount"]) == truth
    assert sum(r["total_discount"] for r in rows.values()) == check["total_discount"]
    assert sum(r["orders_applied"] for r in rows.values()) > check["orders_applied"]


def test_q04_retention_is_a_share(small_landing):
    rows = oracle(small_landing, "q04_cohort_retention")
    assert all(0 <= r["retention"] <= 1 for r in rows)
    assert {r["months_after"] for r in rows} == set(range(1, 7))


def test_q06_finds_every_price_change(small_landing, small):
    rows = oracle(small_landing, "q06_price_change_impact")
    changes = scalar(
        small,
        """
        select count(*) from (
            select list_price,
                   lag(list_price) over (partition by product_id order by updated_at) as before
            from product
        ) where before is not null and before <> list_price""",
    )
    assert len(rows) == changes > 0
    assert all(r["old_price"] != r["new_price"] for r in rows)


def test_q07_hours_and_revenue_add_up(small_landing, small, small_manifest):
    rows = oracle(small_landing, "q07_revenue_per_shift_hour")
    hours = scalar(small, "select sum(epoch(shift_end - shift_start)) / 3600 from shift_final")
    assert sum(r["worked_hours"] for r in rows) == pytest.approx(hours)
    assert sum(r["net_revenue"] for r in rows) == total_net(small_manifest)


def test_q09_counts_only_stores_open_through_both_months(small_landing, small):
    rows = {r["month_start"]: r for r in oracle(small_landing, "q09_same_store_growth")}
    stores = small.execute("select opened_on, closed_on from store_final").fetchall()
    for month, row in rows.items():
        last_year = month.replace(year=month.year - 1)
        next_month = date(month.year + month.month // 12, month.month % 12 + 1, 1)
        expected = sum(
            opened <= last_year and (closed is None or closed >= next_month)
            for opened, closed in stores
        )
        assert row["comparable_stores"] == expected, month
    # The store that closed in February 2025 counts in January, not from February on.
    assert rows[date(2025, 1, 1)]["comparable_stores"] > rows[date(2025, 2, 1)]["comparable_stores"]


def test_q10_has_ten_ranked_pairs_per_quarter(small_landing):
    rows = oracle(small_landing, "q10_product_pairs")
    quarters = {r["quarter_start"] for r in rows}
    assert len(quarters) == 6
    for quarter in quarters:
        ranks = [r["pair_rank"] for r in rows if r["quarter_start"] == quarter]
        assert sorted(ranks) == list(range(1, 11))
    assert all(r["product_a"] < r["product_b"] for r in rows)
