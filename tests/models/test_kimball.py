"""The Kimball star: SCD2 dimensions, facts at the right versions, incremental = full."""

import json
from datetime import date

import pytest

from museum.warehouse import Paths, build

from ..conftest import attach
from ..helpers import scalar

SCD2 = {
    "customer": "dim_customer where customer_key <> -1",
    "product": "dim_product",
    "store": "dim_store",
    "employee": "dim_employee",
}
TABLES = (
    "dim_date",
    "dim_channel",
    "dim_promotion",
    "dim_geography",
    "dim_store",
    "dim_product",
    "dim_customer",
    "dim_employee",
    "fct_sales_line",
    "bridge_promotion_group",
    "fct_shift",
)


@pytest.mark.parametrize("entity", sorted(SCD2))
def test_versions_match_staging(small_kimball, entity):
    with attach(small_kimball, "staging", "kimball") as con:
        rows = scalar(con, f"select count(*) from kimball.{SCD2[entity]}")
        versions = scalar(con, f"select count(*) from staging.stg_{entity}__versions")
    assert rows == versions


def test_fact_grain_matches_staging_lines(small_kimball):
    with attach(small_kimball, "staging", "kimball") as con:
        assert scalar(con, "select count(*) from kimball.fct_sales_line") == scalar(
            con, "select count(*) from staging.stg_order_line"
        )
        assert scalar(con, "select count(*) from kimball.fct_shift") == scalar(
            con, "select count(*) from staging.stg_shift"
        )


@pytest.mark.parametrize("entity", sorted(SCD2))
def test_facts_point_to_the_version_in_effect(small_kimball, entity):
    """As-was: each sale joins the version valid at the order time, late sales included.

    The only exception is the early-fact rule: a sale rung up before the employee's first
    HR row exists takes that first version.
    """
    sql = f"""
        select count(*)
        from kimball.fct_sales_line as f
        join kimball.dim_{entity} as d on d.{entity}_key = f.{entity}_key
        where f.{entity}_key <> -1
          and not (f.ordered_at >= d.valid_from and f.ordered_at < d.valid_to)
          and not (f.ordered_at < d.valid_from and d.version_number = 1)"""
    with attach(small_kimball, "kimball") as con:
        assert scalar(con, sql) == 0


def test_late_sales_are_covered(small_kimball):
    sql = """
        select count(*)
        from kimball.fct_sales_line as f
        join staging.stg_sales_order as o using (order_id)
        where o._load_date > cast(o.ordered_at as date)"""
    with attach(small_kimball, "staging", "kimball") as con:
        assert scalar(con, sql) > 0


def test_guests_use_the_guest_row(small_kimball):
    with attach(small_kimball, "kimball") as con:
        guests = scalar(con, "select count(*) from kimball.fct_sales_line where customer_id = -1")
        guest_rows = scalar(
            con, "select count(*) from kimball.fct_sales_line where customer_key = -1"
        )
    assert guests == guest_rows > 0


def test_net_revenue_matches_the_manifest(small_kimball, small_manifest):
    manifest = json.loads(small_manifest.read_text(encoding="utf-8"))
    sql = "select sum(net_amount) from kimball.fct_sales_line where order_status = 'completed'"
    with attach(small_kimball, "kimball") as con:
        assert scalar(con, sql) == manifest["net_revenue"]["total"]


def test_incremental_equals_full_refresh(small_kimball, small_data_dir, tmp_path):
    """Build up to a date, load the remaining days incrementally, compare with a fresh build.

    The last ten days contain late orders and corrections to earlier orders, so this also
    checks that corrections replace the old fact rows.
    """
    stepwise = Paths.for_scale(small_data_dir, "small", warehouse=tmp_path / "stepwise")
    build("kimball", stepwise, as_of=date(2025, 6, 20))
    build("kimball", stepwise)
    full = small_kimball.database("kimball").as_posix()
    with attach(stepwise, "kimball") as con:
        con.execute(f"attach '{full}' as full_refresh (read_only)")
        for table in TABLES:
            for left, right in (("kimball", "full_refresh"), ("full_refresh", "kimball")):
                diff = f"select count(*) from (from {left}.{table} except all from {right}.{table})"
                assert scalar(con, diff) == 0, f"{table}: {left} has rows {right} lacks"
