"""The Data Vault macro library on a tiny fixture dbt project (ADR-0003).

Three loads of a few rows exercise every rule: a hub fed by two sources, a link that sees
the same relationship twice, a satellite with an unchanged re-delivery and several
versions of one key, and an effectivity satellite whose driving key moves. The same data
is loaded in one batch and day by day, and a load is repeated to check idempotence.
"""

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

import duckdb
import pytest

from museum.warehouse import PROJECT_DIR

MACROS = PROJECT_DIR / "macros" / "data_vault"
DAYS = ("2024-01-01", "2024-01-02", "2024-01-03")

CUSTOMERS = """
    (1, 'W1', 'An',   timestamp '2024-01-01 09:00', date '2024-01-01'),
    (1, 'W1', 'An',   timestamp '2024-01-02 09:00', date '2024-01-02'),
    (2, 'W1', 'Binh', timestamp '2024-01-02 10:00', date '2024-01-02'),
    (1, 'W2', 'Anh',  timestamp '2024-01-03 08:00', date '2024-01-03')
"""
ORDERS = """
    (10, 1, timestamp '2024-01-01 12:00', date '2024-01-01'),
    (11, 3, timestamp '2024-01-03 12:00', date '2024-01-03'),
    (12, 1, timestamp '2024-01-03 13:00', date '2024-01-03')
"""

MODELS = {
    "stg_customer__versions.sql": f"""
        {{{{ config(materialized='table') }}}}
        select * from (values {CUSTOMERS})
            as t(customer_id, ward_code, full_name, updated_at, _load_date)
        where _load_date <= cast('{{{{ var("as_of") }}}}' as date)
    """,
    "stg_order__versions.sql": f"""
        {{{{ config(materialized='table') }}}}
        select * from (values {ORDERS}) as t(order_id, customer_id, updated_at, _load_date)
        where _load_date <= cast('{{{{ var("as_of") }}}}' as date)
    """,
    "hub_customer.sql": """{{ dv_hub('customer_hk', ['customer_id'], [
        {'model': 'stg_customer__versions', 'columns': ['customer_id']},
        {'model': 'stg_order__versions', 'columns': ['customer_id']}]) }}""",
    "link_customer_ward.sql": """{{ dv_link('customer_ward_hk', [
        {'key': 'customer_hk', 'columns': ['customer_id']},
        {'key': 'ward_hk', 'columns': ['ward_code']}], 'stg_customer__versions') }}""",
    "sat_customer.sql": """{{ dv_sat('customer_hk', ['customer_id'], ['full_name'],
        'stg_customer__versions') }}""",
    "eff_sat_customer_ward.sql": """{{ dv_eff_sat('customer_ward_hk',
        {'key': 'customer_hk', 'columns': ['customer_id']},
        {'key': 'ward_hk', 'columns': ['ward_code']}, 'stg_customer__versions') }}""",
    "sat_customer_order.sql": """{{ dv_sat('customer_hk', ['customer_id'], ['order_id'],
        'stg_order__versions') }}""",
    "pit_customer.sql": """{{ dv_pit('hub_customer', 'customer_hk', [
        {'model': 'sat_customer', 'alias': 'profile', 'key': 'customer_hk',
         'pointer': 'customer_hk'},
        {'model': 'sat_customer_order', 'alias': 'last_order', 'key': 'customer_hk',
         'pointer': 'customer_hk'}]) }}""",
}
VAULT = (
    "hub_customer",
    "link_customer_ward",
    "sat_customer",
    "eff_sat_customer_ward",
    "sat_customer_order",
    "pit_customer",
)


def make_project(root: Path) -> Path:
    project = root / "project"
    shutil.copytree(MACROS, project / "macros")
    (project / "models").mkdir(parents=True)
    for name, sql in MODELS.items():
        (project / "models" / name).write_text(sql, encoding="utf-8")
    (project / "dbt_project.yml").write_text(
        "name: dv_fixture\nversion: '1.0'\nconfig-version: 2\nprofile: dv_fixture\n"
        "models:\n  dv_fixture:\n    +materialized: incremental\n"
        "    +incremental_strategy: append\n",
        encoding="utf-8",
    )
    database = (root / "vault.duckdb").as_posix()
    (project / "profiles.yml").write_text(
        f"dv_fixture:\n  target: t\n  outputs:\n    t:\n      type: duckdb\n"
        f"      path: '{database}'\n      threads: 1\n",
        encoding="utf-8",
    )
    return project


def run(project: Path, as_of: str) -> None:
    args = [
        sys.executable,
        "-c",
        "import sys; from dbt.cli.main import cli; sys.exit(cli())",
        "run",
        "--project-dir",
        str(project),
        "--profiles-dir",
        str(project),
        "--target-path",
        str(project / "target"),
        "--log-path",
        str(project / "logs"),
        "--vars",
        json.dumps({"as_of": as_of}),
    ]
    env = {**os.environ, "DBT_SEND_ANONYMOUS_USAGE_STATS": "false"}
    completed = subprocess.run(args, env=env, capture_output=True, text=True, check=False)
    assert completed.returncode == 0, completed.stdout[-3000:]


def snapshot(root: Path) -> dict[str, list[tuple]]:
    with duckdb.connect(str(root / "vault.duckdb"), read_only=True) as con:
        return {t: sorted(con.execute(f"select * from {t}").fetchall(), key=str) for t in VAULT}


@pytest.fixture(scope="module")
def one_batch(tmp_path_factory) -> dict:
    root = tmp_path_factory.mktemp("dv_batch")
    run(make_project(root), DAYS[-1])
    return snapshot(root)


@pytest.fixture(scope="module")
def day_by_day(tmp_path_factory) -> tuple[dict, dict]:
    root = tmp_path_factory.mktemp("dv_daily")
    project = make_project(root)
    for day in DAYS:
        run(project, day)
    loaded = snapshot(root)
    run(project, DAYS[-1])  # the same load again
    return loaded, snapshot(root)


def test_hub_dedupes_business_keys_across_sources(one_batch):
    rows = {(r[1], r[2].isoformat(), r[3]) for r in one_batch["hub_customer"]}
    assert rows == {
        (1, "2024-01-01", "stg_customer__versions"),
        (2, "2024-01-02", "stg_customer__versions"),
        (3, "2024-01-03", "stg_order__versions"),
    }


def test_link_dedupes_key_combinations(one_batch):
    assert len(one_batch["link_customer_ward"]) == 3


def test_satellite_inserts_only_changes_including_several_versions_in_one_batch(one_batch):
    rows = [r for r in one_batch["sat_customer"] if r[-1] != "SYSTEM"]
    names = sorted((r[2], r[4].isoformat()) for r in rows)
    # The unchanged re-delivery of customer 1 on day 2 is not a new row.
    assert names == [("An", "2024-01-01"), ("Anh", "2024-01-03"), ("Binh", "2024-01-02")]
    assert sum(r[-1] == "SYSTEM" for r in one_batch["sat_customer"]) == 1  # the ghost row


def test_effectivity_satellite_closes_the_previous_relationship(one_batch):
    with_dates = sorted((r[2], r[4].isoformat()) for r in one_batch["eff_sat_customer_ward"])
    assert with_dates == [
        (False, "2024-01-03"),  # customer 1 leaves W1 ...
        (True, "2024-01-01"),
        (True, "2024-01-02"),
        (True, "2024-01-03"),  # ... and joins W2 in the same load
    ]


def test_pit_points_to_ghost_rows_until_a_satellite_has_data(one_batch):
    hub = {r[0]: r[1] for r in one_batch["hub_customer"]}
    rows = sorted(
        (hub[r[0]], r[1].isoformat(), r[3].isoformat(), r[5].isoformat())
        for r in one_batch["pit_customer"]
    )
    assert rows == [
        (1, "2024-01-01", "2024-01-01", "2024-01-01"),
        (1, "2024-01-03", "2024-01-03", "2024-01-03"),
        (2, "2024-01-02", "2024-01-02", "1900-01-01"),  # no order yet: ghost
        (3, "2024-01-03", "1900-01-01", "2024-01-03"),  # no profile yet: ghost
    ]


def test_day_by_day_equals_one_batch(one_batch, day_by_day):
    loaded, _ = day_by_day
    assert loaded == one_batch


def test_running_the_same_load_twice_changes_nothing(day_by_day):
    loaded, reloaded = day_by_day
    assert reloaded == loaded
