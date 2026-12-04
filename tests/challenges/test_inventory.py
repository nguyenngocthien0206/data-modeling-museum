"""N2.2 inventory: the data, stock reconciliation, the recipe change and all four solutions."""

import json

import duckdb
import pytest

from museum.challenges import find
from museum.challenges.run import extend_landing, link_tree, load_data_module
from museum.cli import main
from museum.generator.reference import build_products
from museum.oracle import landing_connection, run_oracle

CHALLENGE = "n2_2_inventory"
TABLES = ("ingredient", "recipe", "goods_receipt", "stock_count", "waste", "sales_order")


@pytest.fixture(scope="module")
def extended(small_landing, tmp_path_factory):
    landings = []
    for name in ("one", "two"):
        landing = tmp_path_factory.mktemp(name) / "landing"
        link_tree(small_landing, landing)
        added = extend_landing(find(CHALLENGE), landing, "small")
        assert added and all("load_date=2025-" in path for path in added)
        landings.append(landing)
    return landings


def test_the_extension_is_deterministic(extended):
    for table in TABLES:
        pattern = "{}/" + table + "/load_date=2025-0[789]-*/*.parquet"
        one, two = (
            duckdb.sql(
                f"select * from read_parquet('{pattern.format(landing.as_posix())}') order by all"
            ).fetchall()
            for landing in extended
        )
        assert one == two and one, table


def test_stock_reconciles_with_the_simulated_shrinkage(extended):
    """Received minus used minus wasted minus the last count is exactly the hidden loss."""
    challenge = find(CHALLENGE)
    module = load_data_module(challenge)
    _, lost = module.simulate(extended[0], challenge.seed)
    rows = run_oracle(challenge.questions[1], extended[0]).rows
    assert rows
    for store, ingredient, received, used, wasted, counted, shrinkage, _ in rows:
        assert shrinkage == received - used - wasted - counted
        assert shrinkage == lost[store, ingredient]
    busy = [rate for _, _, _, used, *_, rate in rows if used > 20_000]
    assert busy
    assert all(module.SHRINK_MIN - 0.002 <= rate <= module.SHRINK_MAX + 0.002 for rate in busy)


def test_only_the_changed_recipe_has_a_second_version(extended):
    module = load_data_module(find(CHALLENGE))
    with landing_connection(extended[0]) as con:
        versions = con.execute(
            """select p.sku, list(distinct r.effective_from order by r.effective_from)
               from landing_recipe as r
               inner join landing_product as p on p.product_id = r.product_id
               group by p.sku"""
        ).fetchall()
    assert len(versions) == len(build_products())  # every product has a recipe
    changed = {sku for sku, dates in versions if len(dates) > 1}
    assert changed and all(sku.startswith(tuple(module.CHANGED_RECIPES)) for sku in changed)
    assert all(dates[0] == module.START for _, dates in versions)
    assert all(
        dates == [module.START, module.RECIPE_CHANGE] for sku, dates in versions if sku in changed
    )


def test_every_sale_is_valued(extended):
    """Deliveries come before the first sale, so every store month of drinks has a cost."""
    rows = run_oracle(find(CHALLENGE).questions[0], extended[0]).rows
    assert len({r[1] for r in rows}) == 3  # July, August, September
    assert all(cups > 0 and cost > 0 for _, _, cups, cost, _ in rows)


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
        assert {r["question"] for r in record["regression"]} == {
            "i01",
            "i02",
            "i03",
            *(f"q{i:02d}" for i in range(1, 11)),
        }


def test_no_main_answer_had_to_change(results):
    for model, record in results.items():
        assert not any(r["answer_overridden"] for r in record["regression"]), model
        assert record["diff"]["question_files_touched"] == 0, model
        assert record["diff"]["lines_removed"] == 0, model
