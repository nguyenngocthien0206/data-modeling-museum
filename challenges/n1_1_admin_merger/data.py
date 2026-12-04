"""N1.1 data: the 2025 administrative merger, then three more months of sales.

On 2025-07-01 provinces merge (the real 2025 merges for the simulated provinces, merges
only) and the district level disappears: the source's ward table gets new two-level wards
(a `province_code` column, no district), every old ward is mapped to exactly one new ward in
a new `admin_unit_mapping` table, and every store and member gets a new version with the
remapped ward code at midnight. Sales then continue from 2025-07-01 to 2025-09-30 with the
generator's own daily step, on the same stores, members, staff and menu (no new members,
tier reviews, price changes or promotions during those months).

Existing extracts are never modified; only new load dates are written.
"""

from __future__ import annotations

from datetime import date, datetime
from pathlib import Path

import duckdb
import pyarrow as pa
import pyarrow.parquet as pq

from museum.generator import load_profile
from museum.generator.landing import LandingWriter
from museum.generator.people import NamePools, build_members, street_pool
from museum.generator.reference import (
    PROVINCES,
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

MERGER_DAY = date(2025, 7, 1)
MERGED_AT = datetime(2025, 7, 1, 0, 0)
EXTENSION_END = date(2025, 9, 30)

# New province (keeps the absorbing province's code and name) -> provinces merged into it.
MERGES = {
    "01": ("01",),
    "79": ("79", "74", "77"),
    "75": ("75", "70"),
    "31": ("31", "30"),
    "48": ("48", "49"),
    "92": ("92", "94", "93"),
    "56": ("56", "58"),
}
WARDS_MERGED = 2  # old wards per new ward, always within one old district


def ward_mapping() -> list[tuple[str, str, str, str]]:
    """(old ward, new ward, new ward name, new province) for every old ward."""
    geo = build_geography()
    is_city = {code: city for code, _, city, _, _ in PROVINCES}
    new_province = {old: new for new, olds in MERGES.items() for old in olds}
    wards_by_district: dict[str, list[str]] = {}
    for ward_code, district_code, _ in geo.wards:
        wards_by_district.setdefault(district_code, []).append(ward_code)
    counter: dict[str, int] = {}
    rows = []
    for district_code in sorted(wards_by_district):
        province = new_province[district_code[:2]]
        wards = sorted(wards_by_district[district_code])
        for i in range(0, len(wards), WARDS_MERGED):
            counter[province] = counter.get(province, 0) + 1
            seq = counter[province]
            code = f"{province}{seq:03d}"
            name = f"Phường {seq}" if is_city[province] else f"Xã {seq}"
            rows.extend((old, code, name, province) for old in wards[i : i + WARDS_MERGED])
    return rows


def _write(landing: Path, table: str, schema: pa.Schema, columns: dict) -> None:
    rows = len(next(iter(columns.values())))
    columns = {**columns, "_load_date": [MERGER_DAY] * rows}
    schema = schema.append(pa.field("_load_date", pa.date32(), nullable=False))
    target = landing / table / f"load_date={MERGER_DAY.isoformat()}" / "part-merger.parquet"
    target.parent.mkdir(parents=True, exist_ok=True)
    pq.write_table(pa.Table.from_pydict(columns, schema=schema), target, compression="zstd")


def _latest(landing: Path, table: str, key: str) -> list[dict]:
    pattern = (landing / table / "*" / "*.parquet").as_posix()
    with duckdb.connect() as con:
        cursor = con.execute(
            f"""select * exclude (_load_date)
                from read_parquet('{pattern}', hive_partitioning = false)
                qualify row_number() over (
                    partition by {key} order by _load_date desc, updated_at desc
                ) = 1
                order by {key}"""
        )
        names = [column[0] for column in cursor.description]
        return [dict(zip(names, row, strict=True)) for row in cursor.fetchall()]


def write_merger(landing: Path) -> None:
    mapping = ward_mapping()
    new_ward = {old: new for old, new, _, _ in mapping}

    wards = sorted({(new, name, province) for _, new, name, province in mapping})
    _write(
        landing,
        "ward",
        pa.schema(
            [
                pa.field("ward_code", pa.string(), nullable=False),
                pa.field("district_code", pa.string()),
                pa.field("ward_name", pa.string(), nullable=False),
                pa.field("province_code", pa.string()),
                pa.field("created_at", pa.timestamp("us"), nullable=False),
                pa.field("updated_at", pa.timestamp("us"), nullable=False),
            ]
        ),
        {
            "ward_code": [w[0] for w in wards],
            "district_code": [None] * len(wards),
            "ward_name": [w[1] for w in wards],
            "province_code": [w[2] for w in wards],
            "created_at": [MERGED_AT] * len(wards),
            "updated_at": [MERGED_AT] * len(wards),
        },
    )
    _write(
        landing,
        "admin_unit_mapping",
        pa.schema(
            [
                pa.field("old_ward_code", pa.string(), nullable=False),
                pa.field("new_ward_code", pa.string(), nullable=False),
                pa.field("effective_date", pa.date32(), nullable=False),
                pa.field("created_at", pa.timestamp("us"), nullable=False),
                pa.field("updated_at", pa.timestamp("us"), nullable=False),
            ]
        ),
        {
            "old_ward_code": [m[0] for m in mapping],
            "new_ward_code": [m[1] for m in mapping],
            "effective_date": [MERGER_DAY] * len(mapping),
            "created_at": [MERGED_AT] * len(mapping),
            "updated_at": [MERGED_AT] * len(mapping),
        },
    )

    # Every store and every member gets its address remapped at midnight.
    writer = LandingWriter(landing)
    for table, key in (("store", "store_id"), ("customer", "customer_id")):
        rows = _latest(landing, table, key)
        for row in rows:
            row["ward_code"] = new_ward[row["ward_code"]]
            row["updated_at"] = MERGED_AT
        writer.write(table, MERGER_DAY, {k: [r[k] for r in rows] for k in rows[0]}, part="merger")


def continue_sales(landing: Path, scale: str) -> None:
    """Run the generator's daily step for the extension days on the base world."""
    base = load_profile(scale)
    extended = base.with_changes(
        end=EXTENSION_END, expect_orders=(0, 10**9), expect_lines=(0, 10**9)
    )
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

    landed_stores = {r["store_id"] for r in _latest(landing, "store", "store_id")}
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


def extend(landing: Path, seed: int, scale: str) -> None:
    write_merger(landing)
    continue_sales(landing, scale)
