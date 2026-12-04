"""N2.1 delivery partner: the data, the identity rule in the oracles, and all four solutions."""

import json
from collections import Counter

import duckdb
import pytest

from museum.challenges import find
from museum.challenges.run import extend_landing, link_tree, load_data_module
from museum.cli import main
from museum.oracle import landing_connection, run_oracle

CHALLENGE = "n2_1_delivery_partner"
TABLES = ("partner_customer", "partner_order", "partner_order_line", "channel", "sales_order")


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


def test_the_match_share_is_the_configured_rate(extended):
    rate = load_data_module(find(CHALLENGE)).MATCH_SHARE
    (row,) = run_oracle(find(CHALLENGE).questions[2], extended[0]).rows
    _, customers, matched, new = row
    assert matched + new == customers
    assert abs(matched / customers - rate) < 0.01


def test_the_identity_rule_on_known_cases(extended):
    """A partner customer with a member's phone is that member, and the member's name wins."""
    with landing_connection(extended[0]) as con:
        pairs = con.execute(
            """select p.partner_customer_id, m.customer_id, m.full_name, p.full_name, p.phone
               from landing_partner_customer as p
               join landing_customer as m
                 on '0' || substr(regexp_replace(p.phone, '[^0-9]', '', 'g'), 3) = m.phone
               where m.full_name <> p.full_name
               order by p.partner_customer_id"""
        ).fetchall()
    assert pairs, "the data must contain matched customers with conflicting names"
    assert all(phone.startswith("+84 ") for *_, phone in pairs)
    spend = {r[0]: r for r in run_oracle(find(CHALLENGE).questions[1], extended[0]).rows}
    matched_refs = {f"member-{customer_id}" for _, customer_id, *_ in pairs}
    found = [spend[ref] for ref in matched_refs if ref in spend]
    assert found
    member_names = {f"member-{c}": name for _, c, name, *_ in pairs}
    assert all(row[1] == member_names[row[0]] for row in found)
    assert not any(ref == f"partner-{pid}" for pid, *_ in pairs for ref in spend)


def test_channels_add_up(extended):
    d01 = run_oracle(find(CHALLENGE).questions[0], extended[0])
    channels = Counter(row[1] for row in d01.rows)
    assert set(channels) == {"dine_in", "takeaway", "delivery"}
    assert channels["delivery"] == 3  # July, August, September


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
            "d01",
            "d02",
            "d03",
            *(f"q{i:02d}" for i in range(1, 11)),
        }


def test_overridden_main_answers_are_reported(results):
    overridden = {
        m: sum(r["answer_overridden"] for r in rec["regression"]) for m, rec in results.items()
    }
    assert overridden == {"3nf": 0, "kimball": 0, "data_vault": 0, "obt": 6}
    assert results["obt"]["diff"]["question_files_touched"] == 6
