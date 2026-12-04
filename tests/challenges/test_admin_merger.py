"""N1.1 administrative merger: the data, the oracles and all four solutions on small."""

import json
from collections import defaultdict

import duckdb
import pytest

from museum.challenges import find
from museum.challenges.run import extend_landing, link_tree, load_data_module
from museum.cli import main
from museum.oracle import run_oracle
from museum.questions import QUESTIONS_DIR, load_question

CHALLENGE = "n1_1_admin_merger"


def data_module():
    return load_data_module(find(CHALLENGE))


@pytest.fixture(scope="module")
def extended(small_landing, tmp_path_factory):
    """Two independent extensions of the small landing, to compare them."""
    landings = []
    for name in ("one", "two"):
        landing = tmp_path_factory.mktemp(name) / "landing"
        link_tree(small_landing, landing)
        added = extend_landing(find(CHALLENGE), landing, "small")
        assert added and all("load_date=2025-" in path for path in added)
        landings.append(landing)
    return landings


def test_every_old_ward_maps_to_exactly_one_new_ward_in_one_old_district():
    module = data_module()
    mapping = module.ward_mapping()
    old_wards = [old for old, _, _, _ in mapping]
    assert len(old_wards) == len(set(old_wards))
    districts = defaultdict(set)
    for old, new, _, province in mapping:
        districts[new].add(old[:4])
        assert province in module.MERGES and old[:2] in module.MERGES[province]
    assert all(len(found) == 1 for found in districts.values())


def test_the_extension_is_deterministic_and_after_the_base_period(extended):
    def content(landing, table):
        pattern = (landing / table / "load_date=2025-*" / "*.parquet").as_posix()
        sql = f"select * from read_parquet('{pattern}', union_by_name = true) order by all"
        return duckdb.sql(sql).fetchall()

    for table in ("ward", "admin_unit_mapping", "store", "customer", "sales_order", "shift"):
        one, two = (content(landing, table) for landing in extended)
        assert one == two and one, table


def test_old_and_new_boundaries_add_up_and_history_does_not_change(extended, small_landing):
    challenge = find(CHALLENGE)
    answers = {q.id: run_oracle(q, extended[0]) for q in challenge.questions}
    old, new = answers["c01"], answers["c02"]
    assert sum(old.column("net_revenue")) == sum(new.column("net_revenue"))
    assert len(new.rows) < len(old.rows)  # provinces merged

    q05 = run_oracle(load_question(QUESTIONS_DIR / "q05_revenue_by_home_province"), small_landing)
    at_order = sorted((r[1], r[3]) for r in q05.rows if r[0] == "at_order")
    assert sorted((r[0], r[2]) for r in answers["c03"].rows) == at_order


@pytest.fixture(scope="module")
def results(small_3nf, small_kimball, small_data_vault, small_obt, small_data_dir):
    assert main(["challenge", "run", CHALLENGE, "--data-dir", str(small_data_dir)]) == 0
    folder = small_data_dir / "small" / "challenges" / CHALLENGE
    return {
        model: json.loads((folder / f"{model}.json").read_text(encoding="utf-8"))
        for model in ("3nf", "kimball", "data_vault", "obt")
    }


def test_every_model_answers_every_question(results):
    for model, record in results.items():
        wrong = [r for r in record["regression"] if not r["ok"]]
        assert not wrong, (model, wrong)
        questions = {r["question"] for r in record["regression"]}
        assert questions == {"c01", "c02", "c03", *(f"q{i:02d}" for i in range(1, 11))} - {"q05"}


def test_shared_staging_change_is_reported_apart(results):
    for model, record in results.items():
        assert record["shared_diff"]["files_added"] == 2, model
        assert not any(c["path"].startswith("warehouse/models/staging/") for c in record["changes"])
        assert record["diff"]["files_changed"] > 0
        assert all(step["wall_seconds"] > 0 for step in record["procedure"])
