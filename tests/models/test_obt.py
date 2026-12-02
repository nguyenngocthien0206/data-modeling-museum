"""The OBT model: an intermediate layer and one wide table per process, incremental = full."""

import json
from datetime import date

from museum.warehouse import Paths, build

from ..conftest import attach
from ..helpers import scalar

TABLES = (
    "int_customer_versions",
    "int_product_versions",
    "int_store_versions",
    "int_employee_versions",
    "int_order_lines",
    "int_order_promotions",
    "int_shifts",
    "obt_sales",
    "obt_shifts",
)


def test_order_measures_add_up_to_the_manifest(small_obt, small_manifest):
    """Allocated line discounts and promotions unnested on first lines both count once."""
    manifest = json.loads(small_manifest.read_text(encoding="utf-8"))
    completed = "from obt.obt_sales where order_status = 'completed'"
    with attach(small_obt, "obt") as con:
        net = scalar(con, f"select sum(net_amount) {completed}")
        allocated = scalar(con, f"select sum(discount_amount) {completed}")
        listed = scalar(
            con,
            f"""select sum(p.discount_amount) from (
                    select unnest(order_promotions) as p {completed} and is_order_first_line)""",
        )
        naive = scalar(
            con,
            f"""select sum(p.discount_amount) from (
                    select unnest(order_promotions) as p {completed})""",
        )
    assert net == manifest["net_revenue"]["total"]
    assert listed == allocated
    # Unnesting on every line instead counts multi-line orders several times.
    assert naive > listed


def test_wide_table_has_one_row_per_order_line(small_obt, small_kimball):
    with attach(small_obt, "obt", "kimball") as con:
        rows = scalar(con, "select count(*) from obt.obt_sales")
        assert rows == scalar(con, "select count(*) from kimball.fct_sales_line")
        assert scalar(con, "select count(*) from obt.obt_shifts") == scalar(
            con, "select count(*) from kimball.fct_shift"
        )


def test_as_is_columns_are_the_newest_versions(small_obt):
    sql = """
        select count(*)
        from obt.obt_sales as s
        join obt.int_customer_versions as v on v.customer_id = s.customer_id and v.is_current
        where s.customer_tier_current is distinct from v.tier_code
           or s.customer_province_code_current is distinct from v.province_code"""
    with attach(small_obt, "obt") as con:
        assert scalar(con, sql) == 0
        changed_tier = scalar(
            con,
            """select count(*) from obt.obt_sales
               where customer_tier_at_order is distinct from customer_tier_current""",
        )
    assert changed_tier > 0


def test_layers_read_only_what_they_should(small_obt):
    manifest = json.loads((small_obt.dbt_target / "manifest.json").read_text(encoding="utf-8"))
    nodes = manifest["nodes"]
    allowed = {"intermediate": {"staging"}, "presentation": {"intermediate"}}
    layers = {}
    for node in nodes.values():
        if node["resource_type"] == "model" and node["fqn"][1] == "obt":
            layer = node["fqn"][2]
            layers[layer] = layers.get(layer, 0) + 1
            parents = {
                nodes[p]["fqn"][1] if nodes[p]["fqn"][1] == "staging" else nodes[p]["fqn"][2]
                for p in node["depends_on"]["nodes"]
            }
            assert parents <= allowed[layer], f"{node['name']} reads {parents - allowed[layer]}"
    assert layers == {"intermediate": 7, "presentation": 2}


def test_incremental_equals_full_refresh(small_obt, small_data_dir, tmp_path):
    """Build up to a date, load the rest incrementally, compare every table both ways.

    The last ten days hold tier changes, price changes, late orders and corrections, so the
    as-is columns of old rows must be rewritten for the tables to match.
    """
    stepwise = Paths.for_scale(small_data_dir, "small", warehouse=tmp_path / "stepwise")
    build("obt", stepwise, as_of=date(2025, 6, 20))
    build("obt", stepwise)
    full = small_obt.database("obt").as_posix()
    with attach(stepwise, "obt") as con:
        con.execute(f"attach '{full}' as full_refresh (read_only)")
        for table in TABLES:
            for left, right in (("obt", "full_refresh"), ("full_refresh", "obt")):
                diff = f"select count(*) from (from {left}.{table} except all from {right}.{table})"
                assert scalar(con, diff) == 0, f"{table}: {left} has rows {right} lacks"
