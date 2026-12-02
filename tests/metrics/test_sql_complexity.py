"""SQL complexity counts on hand-made fixtures, and their independence from layout."""

import pytest

from museum.metrics.sql_complexity import measure, measure_answers
from museum.questions import discover
from museum.questions.runner import answers

NESTED_CTES = """
with a as (select id, amount from sales),
b as (
    with c as (select id from a where amount > 0)
    select id from c
)
select count(*) from b
"""

CORRELATED = """
select s.id,
       (select max(p.price) from products as p where p.id = s.product_id) as top_price
from sales as s
where exists (select 1 from returns as r where r.sale_id = s.id)
  and s.store_id in (select id from stores where open)
"""

SELF_JOIN = """
select a.order_id, a.product_id as product_a, b.product_id as product_b
from lines as a
join lines as b on b.order_id = a.order_id and b.product_id > a.product_id
"""

WINDOW = """
select store_id, day,
       sum(net) over (partition by store_id order by day rows 6 preceding) as rolling,
       row_number() over (partition by store_id order by net desc) as rank_in_store
from daily
qualify rank_in_store <= 3
"""


def test_nested_ctes():
    counts = measure(NESTED_CTES)
    assert (counts.ctes, counts.joins, counts.subqueries) == (3, 0, 0)
    # CTE names are not tables; only `sales` is read.
    assert counts.tables == 1


def test_correlated_subqueries():
    counts = measure(CORRELATED)
    assert counts.subqueries == 3
    assert counts.tables == 4
    assert (counts.joins, counts.ctes, counts.window_functions) == (0, 0, 0)


def test_self_join_counts_one_join_and_one_table():
    counts = measure(SELF_JOIN)
    assert (counts.joins, counts.tables) == (1, 1)


def test_window_functions():
    counts = measure(WINDOW)
    assert counts.window_functions == 2
    assert counts.tables == 1


def test_table_functions_are_not_tables():
    assert measure("select i from range(1, 7) as r(i) join months as m on m.n = r.i").tables == 1


@pytest.mark.parametrize("sql", [NESTED_CTES, CORRELATED, SELF_JOIN, WINDOW])
def test_layout_does_not_change_any_count(sql):
    squashed = " ".join(sql.split())
    shouting = sql.upper().replace("\n", "\n\n    ")
    commented = "-- a comment\n" + sql.replace("\n", "  -- why\n", 1)
    reference = measure(sql)
    for variant in (squashed, shouting, commented):
        assert measure(variant) == reference


def test_every_answer_file_parses():
    records = measure_answers()
    expected = sum(len(answers(q)) for q in discover())
    assert len(records) == expected > 0
    assert all(r["lines"] > 0 and r["tables"] > 0 for r in records)
