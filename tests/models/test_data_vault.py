"""The Data Vault model on small: insert-only raw vault, PITs, bridge, information mart."""

import json
from datetime import date

import pytest

from museum.warehouse import Paths, build

from ..conftest import attach
from ..helpers import scalar

# Satellite -> (staging versions, parent columns, payload columns).
SATELLITES = {
    "sat_customer_pii": (
        "customer",
        "customer_id",
        "full_name, phone, email, date_of_birth, gender, address_line",
    ),
    "sat_customer_membership": ("customer", "customer_id", "tier_code, joined_at"),
    "sat_store": (
        "store",
        "store_id",
        "store_code, store_name, address_line, opened_on, closed_on, status",
    ),
    "sat_product": ("product", "product_id", "sku, product_name, category_id, size, is_active"),
    "sat_product_price": ("product", "product_id", "list_price"),
    "sat_employee": (
        "employee",
        "employee_id",
        "full_name, role, home_store_id, hired_on, terminated_on",
    ),
    "sat_order": ("sales_order", "order_id", "ordered_at, status, channel_code"),
    "sat_order_line": (
        "order_line",
        "order_id, product_id, line_no",
        "quantity, unit_price, line_amount",
    ),
    "sat_order_promotion": ("order_promotion", "order_id, promotion_id", "discount_amount"),
    "sat_shift": ("shift", "employee_id, store_id, shift_id", "shift_start, shift_end"),
}


def vault_tables(con) -> list[str]:
    return [
        row[0]
        for row in con.execute(
            "select table_name from duckdb_tables() where database_name = 'data_vault' order by 1"
        ).fetchall()
    ]


@pytest.mark.parametrize("satellite", sorted(SATELLITES))
def test_satellite_rows_are_the_distinct_versions_in_staging(small_data_vault, satellite):
    """One row per version whose payload differs from the previous version, plus the ghost."""
    source, parent, payload = SATELLITES[satellite]
    changes = f"""
        select count(*) from (
            select
                row({payload}) as state,
                lag(row({payload})) over (
                    partition by {parent} order by _load_date, updated_at
                ) as previous
            from staging.stg_{source}__versions
        ) where previous is null or previous is distinct from state"""
    with attach(small_data_vault, "staging", "data_vault") as con:
        expected = scalar(con, changes)
        stored = scalar(con, f"select count(*) from data_vault.{satellite}")
    assert stored == expected + 1


def test_every_pit_pointer_resolves_with_an_inner_join(small_data_vault):
    """Ghost rows make every pointer land somewhere, so PIT look-ups never need outer joins."""
    with attach(small_data_vault, "data_vault") as con:
        pit = scalar(con, "select count(*) from data_vault.pit_customer")
        joined = scalar(
            con,
            """select count(*) from data_vault.pit_customer as p
               join data_vault.sat_customer_pii as a
                 on a.customer_hk = p.pii_hk and a.load_date = p.pii_load_date
               join data_vault.sat_customer_membership as m
                 on m.customer_hk = p.membership_hk and m.load_date = p.membership_load_date""",
        )
    assert joined == pit > 0


def test_raw_vault_holds_no_derived_columns(small_data_vault):
    """Hard rules only: no end dates, no current flags, no computed measures (DV01, DV16)."""
    with attach(small_data_vault, "data_vault") as con:
        columns = con.execute(
            """select table_name, column_name from duckdb_columns()
               where database_name = 'data_vault'
                 and (table_name like 'hub_%' or table_name like 'link_%'
                      or table_name like 'sat_%' or table_name like 'eff_sat_%')"""
        ).fetchall()
    derived = {"valid_to", "eff_to", "end_date", "is_current", "net_amount", "shift_hours"}
    assert not [c for c in columns if c[1] in derived]


def test_layers_read_only_what_they_should(small_data_vault):
    """Raw vault from staging only; business vault from the vault; the mart from the vault."""
    manifest = json.loads(
        (small_data_vault.dbt_target / "manifest.json").read_text(encoding="utf-8")
    )
    nodes = manifest["nodes"]
    allowed = {
        "raw_vault": {"staging"},
        "business_vault": {"raw_vault", "business_vault"},
        "info_mart": {"raw_vault", "business_vault", "info_mart"},
    }
    layers = {}
    for node in nodes.values():
        if node["resource_type"] == "model" and node["fqn"][1] == "data_vault":
            parents = {
                nodes[p]["fqn"][1] if nodes[p]["fqn"][1] == "staging" else nodes[p]["fqn"][2]
                for p in node["depends_on"]["nodes"]
            }
            layer = node["fqn"][2]
            layers[layer] = layers.get(layer, 0) + 1
            assert parents <= allowed[layer], f"{node['name']} reads {parents - allowed[layer]}"
    assert layers == {"raw_vault": 34, "business_vault": 4, "info_mart": 10}


def test_net_revenue_matches_the_manifest(small_data_vault, small_manifest):
    total = json.loads(small_manifest.read_text(encoding="utf-8"))["net_revenue"]["total"]
    sql = "select sum(net_amount) from data_vault.fct_sales_line where order_status = 'completed'"
    with attach(small_data_vault, "data_vault") as con:
        assert scalar(con, sql) == total


def test_daily_loads_equal_one_full_load(small_data_vault, small_data_dir, tmp_path):
    """A bulk load up to a date, then one load per day, gives the same rows in every table.

    Insert-only structures make this strict: a row loaded twice or out of order would show.
    """
    stepwise = Paths.for_scale(small_data_dir, "small", warehouse=tmp_path / "stepwise")
    for as_of in (date(2025, 6, 27), date(2025, 6, 28), date(2025, 6, 29), None):
        build("data_vault", stepwise, as_of=as_of)
    full = small_data_vault.database("data_vault").as_posix()
    with attach(stepwise, "data_vault") as con:
        con.execute(f"attach '{full}' as full_load (read_only)")
        tables = vault_tables(con)
        assert len(tables) == 48
        for table in tables:
            for left, right in (("data_vault", "full_load"), ("full_load", "data_vault")):
                diff = f"select count(*) from (from {left}.{table} except all from {right}.{table})"
                assert scalar(con, diff) == 0, f"{table}: {left} has rows {right} lacks"
