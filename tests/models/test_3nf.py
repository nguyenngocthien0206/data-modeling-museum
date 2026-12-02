"""The 3NF model: a nonvolatile EDW core, a mart fed only from it, incremental = full."""

import json
from collections import Counter
from datetime import date

from museum.warehouse import Paths, build

from ..conftest import attach
from ..helpers import scalar

CORE = (
    "geo_province",
    "geo_district",
    "geo_ward",
    "channel",
    "membership_tier",
    "product_category",
    "store",
    "store_status_history",
    "customer",
    "customer_tier_history",
    "customer_address_history",
    "product",
    "product_price_history",
    "promotion",
    "employee",
    "employee_assignment_history",
    "sales_order",
    "order_line",
    "order_promotion",
    "shift",
)
MART = (
    "dim_date",
    "dim_channel",
    "dim_promotion",
    "dim_store",
    "dim_product",
    "dim_employee",
    "dim_customer",
    "bridge_promotion_group",
    "fct_sales_line",
    "fct_shift",
)


def test_every_landed_version_of_a_transaction_is_kept(small_3nf, small):
    """Corrections and voids are new rows in the EDW, never overwrites."""
    per_order = "select order_id, count(*) from {} group by order_id"
    landed = Counter(dict(small.execute(per_order.format("sales_order")).fetchall()))
    with attach(small_3nf, "3nf") as con:
        kept = Counter(dict(con.execute(per_order.format("three_nf.sales_order")).fetchall()))
        corrected = scalar(con, "select count(*) from three_nf.sales_order where not is_current")
    assert kept == landed
    assert corrected > 0
    for table, keys in (("order_line", "order_id, line_no"), ("shift", "shift_id")):
        rows = scalar(small, f"select count(*) from {table}")
        distinct = scalar(small, f"select count(distinct ({keys})) from {table}")
        with attach(small_3nf, "3nf") as con:
            assert scalar(con, f"select count(*) from three_nf.{table}") == rows
            assert (
                scalar(con, f"select count(*) from three_nf.{table} where is_current") == distinct
            )


def test_superseded_versions_point_to_their_successor(small_3nf):
    with attach(small_3nf, "3nf") as con:
        assert (
            scalar(
                con,
                """select count(*) from three_nf.sales_order
               where (superseded_at is null) <> is_current""",
            )
            == 0
        )


def test_net_revenue_matches_the_manifest_on_both_layers(small_3nf, small_manifest):
    total = json.loads(small_manifest.read_text(encoding="utf-8"))["net_revenue"]["total"]
    core = """
        select sum(l.line_amount) - (
            select sum(op.discount_amount)
            from three_nf.order_promotion as op
            join three_nf.sales_order as o on o.order_key = op.order_key
            where op.is_current and o.is_current and o.status = 'completed')
        from three_nf.order_line as l
        join three_nf.sales_order as o on o.order_key = l.order_key
        where l.is_current and o.is_current and o.status = 'completed'"""
    mart = "select sum(net_amount) from three_nf.fct_sales_line where order_status = 'completed'"
    with attach(small_3nf, "3nf") as con:
        assert scalar(con, core) == total
        assert scalar(con, mart) == total


def test_mart_reads_only_the_edw(small_3nf):
    """CIF: data marts are fed by the warehouse, never by staging or sources (N12)."""
    manifest = json.loads((small_3nf.dbt_target / "manifest.json").read_text(encoding="utf-8"))
    nodes = manifest["nodes"]
    mart = [
        n
        for n in nodes.values()
        if n["resource_type"] == "model" and n["fqn"][1:3] == ["3nf", "mart"]
    ]
    assert len(mart) == len(MART)
    for node in mart:
        for parent in node["depends_on"]["nodes"]:
            assert nodes[parent]["fqn"][1] == "3nf", f"{node['name']} reads {parent}"
        assert not node["sources"]


def test_core_reads_only_staging(small_3nf):
    manifest = json.loads((small_3nf.dbt_target / "manifest.json").read_text(encoding="utf-8"))
    nodes = manifest["nodes"]
    core = [
        n
        for n in nodes.values()
        if n["resource_type"] == "model" and n["fqn"][1:3] == ["3nf", "core"]
    ]
    assert len(core) == len(CORE)
    for node in core:
        for parent in node["depends_on"]["nodes"]:
            assert nodes[parent]["fqn"][1] == "staging", f"{node['name']} reads {parent}"


def test_incremental_equals_full_refresh(small_3nf, small_data_dir, tmp_path):
    """Build up to a date, load the rest incrementally, compare every table both ways.

    The last ten days hold late orders and corrections to earlier orders, so this checks
    that new versions are appended, old ones flagged, and the mart follows.
    """
    stepwise = Paths.for_scale(small_data_dir, "small", warehouse=tmp_path / "stepwise")
    build("3nf", stepwise, as_of=date(2025, 6, 20))
    build("3nf", stepwise)
    full = small_3nf.database("3nf").as_posix()
    with attach(stepwise, "3nf") as con:
        con.execute(f"attach '{full}' as full_refresh (read_only)")
        for table in (*CORE, *MART):
            for left, right in (("three_nf", "full_refresh"), ("full_refresh", "three_nf")):
                diff = f"select count(*) from (from {left}.{table} except all from {right}.{table})"
                assert scalar(con, diff) == 0, f"{table}: {left} has rows {right} lacks"
