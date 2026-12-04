"""N2.3 app events: the data, its link to the sales, and all four solutions."""

import json

import duckdb
import pytest

from museum.challenges import find
from museum.challenges.run import extend_landing, link_tree, load_data_module
from museum.cli import main
from museum.oracle import landing_connection

CHALLENGE = "n2_3_app_events"
TABLES = ("app_event", "sales_order", "order_line")
LINES = """
    create view final_orders as
    select * from landing_sales_order
    qualify row_number() over (partition by order_id order by _load_date desc, updated_at desc) = 1;
    create view final_lines as
    select * from landing_order_line
    qualify row_number() over (
        partition by order_id, line_no order by _load_date desc, updated_at desc
    ) = 1;
"""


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


def test_the_volume_is_about_ten_events_per_order_line(extended):
    module = load_data_module(find(CHALLENGE))
    with landing_connection(extended[0]) as con:
        con.execute(LINES)
        events, lines = con.execute(
            """select
                   (select count(distinct event_id) from landing_app_event),
                   (select count(*)
                    from final_lines as l
                    inner join final_orders as o on o.order_id = l.order_id
                    where o.ordered_at >= ?)""",
            [module.START],
        ).fetchone()
    assert 0.9 * module.EVENTS_PER_LINE <= events / lines <= 1.1 * module.EVENTS_PER_LINE


def test_every_checkout_order_exists_and_matches_its_cart(extended):
    """A buying session adds exactly its order's lines, net of what it removed again."""
    with landing_connection(extended[0]) as con:
        con.execute(LINES)
        missing = con.execute(
            """select count(*)
               from landing_app_event as e
               where e.order_id is not null
                 and e.order_id not in (select order_id from landing_sales_order)"""
        ).fetchone()[0]
        mismatched, buying = con.execute(
            """with events as (
                   select distinct on (event_id) *
                   from landing_app_event
                   order by event_id, _load_date desc
               ),
               orders as (
                   select session_id, max(order_id) as order_id
                   from events
                   group by session_id
                   having count(order_id) > 0
               ),
               carts as (
                   select o.order_id, e.product_id,
                          sum(case when e.event_type = 'add_to_cart' then e.quantity
                                   else -e.quantity end) as quantity
                   from events as e
                   inner join orders as o on o.session_id = e.session_id
                   where e.event_type in ('add_to_cart', 'remove_from_cart')
                   group by o.order_id, e.product_id
                   having sum(case when e.event_type = 'add_to_cart' then e.quantity
                                   else -e.quantity end) <> 0
               ),
               lines as (
                   select order_id, product_id, sum(quantity) as quantity
                   from final_lines
                   where order_id in (select order_id from orders)
                   group by order_id, product_id
               )
               select
                   (select count(*) from (
                       (select * from carts except select * from lines)
                       union all
                       (select * from lines except select * from carts)
                   )),
                   (select count(*) from orders)"""
        ).fetchone()
    assert missing == 0
    assert buying > 0 and mismatched == 0


def test_some_sessions_sync_late_and_some_are_anonymous(extended):
    with landing_connection(extended[0]) as con:
        late, anonymous, owned = con.execute(
            """select
                   count(distinct session_id)
                       filter (where cast(received_at as date) > cast(event_at as date)),
                   count(distinct session_id) filter (where customer_id is null),
                   count(distinct device_id) filter (where customer_id is not null)
               from landing_app_event"""
        ).fetchone()
    assert late > 0 and anonymous > 0 and owned > 0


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
            "e01",
            "e02",
            "e03",
            *(f"q{i:02d}" for i in range(1, 11)),
        }


def test_no_main_answer_had_to_change(results):
    for model, record in results.items():
        assert not any(r["answer_overridden"] for r in record["regression"]), model
        assert record["diff"]["question_files_touched"] == 0, model
        assert record["diff"]["lines_removed"] == 0, model


def test_storage_and_a_week_of_daily_loads_are_measured(results):
    for model, record in results.items():
        storage = record["storage"]
        assert storage["compact_bytes"] > 0, model
        assert all(rows > 0 for rows in storage["rows"].values()), model
        days = record["incremental"]
        assert len(days) == find(CHALLENGE).incremental_days, model
        assert all(day["rows_changed"] > 0 for day in days), model
