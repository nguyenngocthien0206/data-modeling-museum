"""G1 personal data erasure: the verifier, the purge, the data and all four procedures."""

import json

import duckdb
import pytest

from museum.challenges import find
from museum.challenges.erasure import scan
from museum.challenges.run import extend_landing, link_tree, load_data_module
from museum.cli import main
from museum.oracle import landing_connection, run_oracle
from museum.questions import discover

CHALLENGE = "g1_erasure"
MODELS = ("3nf", "kimball", "data_vault", "obt")


def test_scan_reads_every_string_column_of_every_table(tmp_path):
    database = tmp_path / "model.duckdb"
    with duckdb.connect(str(database)) as con:
        con.execute("create table person as select 'An' as name, '0901' as phone, 7 as n")
        con.execute("create table other as select 'Binh' as name")
        con.execute("create view seen as select 'An' as name")
    assert scan(database, ["An", "0901", "7"]) == {"person.name": 1, "person.phone": 1}
    assert scan(database, ["Chi"]) == {}
    assert scan(database, []) == {}


@pytest.fixture(scope="module")
def landing(small_landing, tmp_path_factory):
    """The small landing linked into a new folder, extended and purged."""
    target = tmp_path_factory.mktemp("g1") / "landing"
    link_tree(small_landing, target)
    added = extend_landing(find(CHALLENGE), target, "small")
    assert sorted(path.split("/")[0] for path in added) == ["customer", "erasure_request"]
    load_data_module(find(CHALLENGE)).purge(target)
    return target


def test_twenty_members_are_chosen_and_half_have_a_history(small_landing):
    module = load_data_module(find(CHALLENGE))
    members = module.chosen_members(small_landing, find(CHALLENGE).seed)
    assert members == module.chosen_members(small_landing, find(CHALLENGE).seed)
    assert len(set(members)) == module.MEMBERS
    with landing_connection(small_landing) as con:
        moved = con.execute(
            """select count(*) from (
                   select customer_id from landing_customer
                   where customer_id in (select unnest(?::bigint[]))
                   group by customer_id having count(distinct address_line) > 1)""",
            [members],
        ).fetchone()[0]
    assert moved == module.WITH_HISTORY


def test_the_purge_blanks_every_version_and_nothing_else(small_landing, landing):
    module = load_data_module(find(CHALLENGE))
    members = module.erased_members(landing)
    personal = " or ".join(f"{c} is not null" for c in module.PERSONAL)
    with landing_connection(landing) as after, landing_connection(small_landing) as before:
        left = after.execute(
            f"""select count(*) from landing_customer
                where customer_id in (select unnest(?::bigint[])) and ({personal})""",
            [members],
        ).fetchone()[0]
        others = (
            "select * exclude (_load_date) from landing_customer "
            "where customer_id not in (select unnest(?::bigint[])) order by all"
        )
        kept = after.execute(others, [members]).fetchall()
        original = before.execute(others, [members]).fetchall()
        # The base landing is linked in; the purge must have replaced files, not edited them.
        still_there = before.execute(
            f"""select count(*) from landing_customer
                where customer_id in (select unnest(?::bigint[])) and ({personal})""",
            [members],
        ).fetchone()[0]
    assert left == 0
    assert kept == original
    assert still_there > 0


def test_the_anonymized_rows_keep_tier_ward_and_orders(small_landing, landing):
    module = load_data_module(find(CHALLENGE))
    members = module.erased_members(landing)
    with landing_connection(landing) as con:
        rows = con.execute(
            """select tier_code, ward_code, joined_at
               from landing_customer
               where customer_id in (select unnest(?::bigint[])) and _load_date = ?
               order by customer_id""",
            [members, module.ERASED_ON],
        ).fetchall()
    with landing_connection(small_landing) as con:
        latest = con.execute(
            """select tier_code, ward_code, joined_at from landing_customer
               where customer_id in (select unnest(?::bigint[]))
               qualify row_number() over (
                   partition by customer_id order by _load_date desc, updated_at desc) = 1
               order by customer_id""",
            [members],
        ).fetchall()
    assert rows == latest and len(rows) == module.MEMBERS


def test_every_main_answer_is_the_same_after_the_erasure(small_landing, landing):
    for question in discover():
        before = run_oracle(question, small_landing)
        after = run_oracle(question, landing)
        assert after.rows == before.rows, question.id


@pytest.fixture(scope="module")
def results(small_3nf, small_kimball, small_data_vault, small_obt, small_data_dir):
    assert main(["challenge", "run", CHALLENGE, "--data-dir", str(small_data_dir)]) == 0
    folder = small_data_dir / "small" / "challenges" / CHALLENGE
    return {
        model: json.loads((folder / f"{model}.json").read_text(encoding="utf-8"))
        for model in MODELS
    }


def test_every_model_ends_without_the_personal_values(results):
    for model, record in results.items():
        erasure = record["erasure"]
        assert erasure["values"] > 0 and erasure["before"], model  # the verifier sees them
        assert erasure["landing_purge"]["files_rewritten"] > 0, model
        assert record["procedure"][-1]["personal_data_left"] == {}, model


def test_every_main_answer_stays_correct(results):
    for model, record in results.items():
        wrong = [r for r in record["regression"] if not r["ok"]]
        assert not wrong, (model, wrong)
        assert {r["question"] for r in record["regression"]} == {f"q{i:02d}" for i in range(1, 11)}
        assert not any(r["answer_overridden"] for r in record["regression"]), model


def test_the_vault_keeps_history_the_others_rebuild_it(results):
    """The ordinary load rebuilds each member's history from the purged landing, except in
    the insert-only vault, which needs its own erasure step."""
    for model, record in results.items():
        first = record["procedure"][0]["personal_data_left"]
        if model == "data_vault":
            assert any(name.startswith("sat_customer_pii.") for name in first)
        else:
            assert first == {}, model
