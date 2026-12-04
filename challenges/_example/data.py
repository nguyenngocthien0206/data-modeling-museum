"""Example challenge data: one product gets a new list price on 2025-07-01.

Adds a single extract after the base period and never touches existing files.
"""

import random
from datetime import date, datetime
from pathlib import Path

import duckdb

from museum.generator.landing import LandingWriter

LOAD_DATE = date(2025, 7, 1)
CHANGED_AT = datetime(2025, 7, 1, 8, 0)
INCREASE = 5000


def extend(landing: Path, seed: int, scale: str) -> None:
    pattern = (landing / "product" / "*" / "*.parquet").as_posix()
    with duckdb.connect() as con:
        cursor = con.execute(
            f"""select * exclude (_load_date)
                from read_parquet('{pattern}', hive_partitioning = false)
                qualify row_number() over (
                    partition by product_id order by _load_date desc, updated_at desc
                ) = 1
                order by product_id"""
        )
        names = [column[0] for column in cursor.description]
        products = [dict(zip(names, row, strict=True)) for row in cursor.fetchall()]
    row = random.Random(seed).choice(products)
    row["list_price"] += INCREASE
    row["updated_at"] = CHANGED_AT
    columns = {name: [value] for name, value in row.items()}
    LandingWriter(landing).write("product", LOAD_DATE, columns, part="example")
