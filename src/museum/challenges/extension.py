"""Helpers for challenge data: read the landing as it stands, and keep the POS selling.

A challenge extends the base landing after its last day. Re-running the generator over a
longer period is not an option (member sign-ups, price changes and promotions are spread
over the whole period, so the base days would change). Instead `continue_sales` rebuilds the
generator's world from the base profile and seed and runs its daily step for the new days:
the same stores, members, staff and menu, with late days and corrections, and no new
members, tier reviews, price changes or promotions.
"""

from __future__ import annotations

from datetime import date
from pathlib import Path

import duckdb

from museum.generator import load_profile
from museum.generator.people import NamePools, build_members, street_pool
from museum.generator.reference import (
    VersionLog,
    build_geography,
    build_price_history,
    build_products,
    build_promotions,
    build_stores,
)
from museum.generator.sales import Catalogue
from museum.generator.seeds import int_seed, stream
from museum.generator.simulate import World, run_day
from museum.generator.workforce import build_workforce


def latest_rows(landing: Path, table: str, key: str) -> list[dict]:
    """The newest landed version of every key of a source table, as dicts."""
    pattern = (landing / table / "*" / "*.parquet").as_posix()
    with duckdb.connect() as con:
        cursor = con.execute(
            f"""select * exclude (_load_date)
                from read_parquet('{pattern}', hive_partitioning = false, union_by_name = true)
                qualify row_number() over (
                    partition by {key} order by _load_date desc, updated_at desc
                ) = 1
                order by {key}"""
        )
        names = [column[0] for column in cursor.description]
        return [dict(zip(names, row, strict=True)) for row in cursor.fetchall()]


def continue_sales(landing: Path, scale: str, end: date) -> None:
    """Run the generator's daily step from the day after the base period up to `end`."""
    base = load_profile(scale)
    extended = base.with_changes(end=end, expect_orders=(0, 10**9), expect_lines=(0, 10**9))
    seed = base.seed
    geo = build_geography()
    streets = street_pool(int_seed(seed, "streets"))
    stores = build_stores(base, geo, streets, VersionLog(), stream(seed, "stores"))
    products = build_products()
    prices = build_price_history(base, products, VersionLog(), stream(seed, "prices"))
    promotions = build_promotions(base, VersionLog(), stream(seed, "promotions"))
    pools = NamePools.from_faker()
    members = build_members(base, stores, geo, pools, streets, stream(seed, "members"))
    workforce = build_workforce(base, stores, pools, stream(seed, "workforce"))

    landed_stores = {r["store_id"] for r in latest_rows(landing, "store", "store_id")}
    if landed_stores != {s.store_id for s in stores}:
        raise RuntimeError("the landing was generated with another seed or profile")

    # The base period ends; trading goes on. Stores that never closed stay open, members
    # who never moved store keep their home store, and staff keep the last day's roster.
    n_base, n_extended = base.n_days, extended.n_days
    for store in stores:
        if store.close_day >= n_base:
            store.close_day = n_extended
    switch = members.home_switch_day
    members.home_switch_day = switch.copy()
    members.home_switch_day[switch >= n_base] = n_extended
    workforce.roster.extend([workforce.roster[-1]] * (n_extended - n_base))

    world = World(
        profile=extended,
        root=landing,
        stores=stores,
        catalogue=Catalogue.build(products, prices),
        promotions=promotions,
        members=members,
        pools=members.pools(len(stores)),
        workforce=workforce,
    )
    for day in range(n_base, n_extended):
        run_day(world, day)


def write_extract(
    landing: Path, table: str, load_date: date, schema, columns: dict, part: str
) -> None:
    """One extract of a source table, for tables the generator does not know (new sources).

    `schema` is a pyarrow schema without `_load_date`; the column is added here, as the
    generator's own writer does.
    """
    import pyarrow as pa
    import pyarrow.parquet as pq

    rows = len(next(iter(columns.values())))
    if rows == 0:
        return
    full = schema.append(pa.field("_load_date", pa.date32(), nullable=False))
    table_data = pa.Table.from_pydict({**columns, "_load_date": [load_date] * rows}, schema=full)
    target = landing / table / f"load_date={load_date.isoformat()}" / f"part-{part}.parquet"
    if target.exists():
        raise FileExistsError(f"{target} was already written")
    target.parent.mkdir(parents=True, exist_ok=True)
    pq.write_table(table_data, target, compression="zstd")
