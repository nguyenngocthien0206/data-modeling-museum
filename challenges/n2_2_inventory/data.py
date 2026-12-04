"""N2.2 data: the chain starts running its stock in a back-office system on 2025-07-01.

Five new source tables arrive:
- `ingredient`: what the stores keep in stock, in grams, millilitres or pieces;
- `recipe`: how much of each ingredient one unit of a product uses, by effective date.
  Every product's recipe is effective from 2025-07-01; Cà phê sữa đá gets a new recipe
  (less condensed milk) from 2025-08-15, announced the day before;
- `goods_receipt`: deliveries to a store (quantity, unit cost), on Mondays and Thursdays
  before opening, plus the first delivery on 2025-07-01; a few unit costs are corrected by
  the supplier a day or a few days later (a new version of the receipt);
- `stock_count`: the counted quantity of every ingredient, every Sunday after closing;
- `waste`: perishables thrown away, recorded after closing.

Stock is simulated per store and ingredient from the POS sales of the same days, which keep
coming (`museum.challenges.extension`): what the recipes say was used, the recorded waste,
and a hidden unrecorded loss (shrinkage, a configured share of recipe use per store and
ingredient), revealed by the counts.

Existing extracts are never modified; only new load dates are written.
"""

from __future__ import annotations

import math
from datetime import date, datetime, time, timedelta
from decimal import Decimal
from pathlib import Path

import duckdb
import numpy as np
import pyarrow as pa

from museum.challenges.extension import continue_sales, write_extract
from museum.generator.reference import build_products

START = date(2025, 7, 1)
END = date(2025, 9, 30)
RECIPE_CHANGE = date(2025, 8, 15)
REGISTERED_AT = datetime(2025, 7, 1, 0, 0)
RECIPE_CHANGE_ANNOUNCED_AT = datetime(2025, 8, 14, 9, 0)

RECEIVED_AT = time(5, 30)  # before the first sale at 06:00
WASTED_AT = time(22, 30)  # after the last sale
COUNTED_AT = time(23, 0)
DELIVERY_WEEKDAYS = (0, 3)  # Monday, Thursday
COUNT_WEEKDAY = 6  # Sunday

COVER = 1.3  # a delivery brings stock up to this multiple of the use until the next one
SHRINK_MIN, SHRINK_MAX = 0.005, 0.03  # unrecorded loss, as a share of recipe use
WASTE_DAY_SHARE = 0.3  # store days on which a perishable is thrown away
CORRECTION_SHARE = 0.02  # receipts whose unit cost the supplier corrects later

# (id, name, unit, pack size, base unit cost in VND, perishable)
INGREDIENTS = (
    (1, "Cà phê hạt", "g", 1000, 300, False),
    (2, "Sữa đặc", "ml", 1000, 60, True),
    (3, "Sữa tươi", "ml", 1000, 35, True),
    (4, "Nước đường", "ml", 1000, 15, False),
    (5, "Trà đen", "g", 500, 250, False),
    (6, "Trà sen", "g", 500, 600, False),
    (7, "Siro đào", "ml", 1000, 120, False),
    (8, "Siro vải", "ml", 1000, 110, False),
    (9, "Trân châu", "g", 1000, 40, True),
    (10, "Bột matcha", "g", 500, 900, False),
    (11, "Bánh cookie nghiền", "g", 1000, 150, False),
    (12, "Bột đá xay", "g", 1000, 120, False),
    (13, "Cam", "piece", 20, 4000, True),
    (14, "Bánh mì que", "piece", 10, 8000, True),
    (15, "Croissant", "piece", 10, 14000, True),
    (16, "Bánh tiramisu", "piece", 10, 18000, True),
    (17, "Ly nhựa", "piece", 100, 1200, False),
)
CUP = 17

# Size M recipes by SKU prefix: ingredient id -> quantity. S and L scale the drink, not the cup.
RECIPES = {
    "CF01": {1: 20, 4: 15, CUP: 1},
    "CF02": {1: 20, 2: 30, CUP: 1},
    "CF03": {1: 10, 2: 25, 3: 60, CUP: 1},
    "CF04": {1: 18, CUP: 1},
    "CF05": {1: 18, 3: 150, CUP: 1},
    "CF06": {1: 18, 3: 120, CUP: 1},
    "TE01": {5: 8, 7: 30, 4: 10, CUP: 1},
    "TE02": {6: 8, 4: 20, CUP: 1},
    "TE03": {5: 8, 8: 30, CUP: 1},
    "TE04": {5: 8, 3: 80, 4: 20, 9: 50, CUP: 1},
    "FR01": {10: 10, 3: 100, 12: 30, CUP: 1},
    "FR02": {11: 25, 3: 100, 12: 30, CUP: 1},
    "BK01": {14: 1},
    "BK02": {15: 1},
    "BK03": {16: 1},
    "JC01": {13: 3, 4: 10, CUP: 1},
}
CHANGED_RECIPES = {"CF02": {1: 20, 2: 25, CUP: 1}}
SIZE_FACTOR = {None: 1.0, "S": 0.8, "M": 1.0, "L": 1.3}

# Supplier price moves: (ingredient id, from, factor). Coffee beans up in August, milk in September.
PRICE_MOVES = ((1, date(2025, 8, 1), 1.12), (3, date(2025, 9, 1), 1.05))

TS = pa.timestamp("us")
SCHEMAS = {
    "ingredient": pa.schema(
        [
            pa.field("ingredient_id", pa.int64(), nullable=False),
            pa.field("ingredient_name", pa.string(), nullable=False),
            pa.field("unit", pa.string(), nullable=False),
            pa.field("created_at", TS, nullable=False),
            pa.field("updated_at", TS, nullable=False),
        ]
    ),
    "recipe": pa.schema(
        [
            pa.field("product_id", pa.int64(), nullable=False),
            pa.field("ingredient_id", pa.int64(), nullable=False),
            pa.field("effective_from", pa.date32(), nullable=False),
            pa.field("quantity", pa.int32(), nullable=False),
            pa.field("created_at", TS, nullable=False),
            pa.field("updated_at", TS, nullable=False),
        ]
    ),
    "goods_receipt": pa.schema(
        [
            pa.field("goods_receipt_id", pa.int64(), nullable=False),
            pa.field("store_id", pa.int64(), nullable=False),
            pa.field("ingredient_id", pa.int64(), nullable=False),
            pa.field("received_at", TS, nullable=False),
            pa.field("quantity", pa.int32(), nullable=False),
            pa.field("unit_cost", pa.decimal128(12, 2), nullable=False),
            pa.field("created_at", TS, nullable=False),
            pa.field("updated_at", TS, nullable=False),
        ]
    ),
    "stock_count": pa.schema(
        [
            pa.field("store_id", pa.int64(), nullable=False),
            pa.field("ingredient_id", pa.int64(), nullable=False),
            pa.field("counted_at", TS, nullable=False),
            pa.field("counted_quantity", pa.int32(), nullable=False),
            pa.field("created_at", TS, nullable=False),
            pa.field("updated_at", TS, nullable=False),
        ]
    ),
    "waste": pa.schema(
        [
            pa.field("waste_id", pa.int64(), nullable=False),
            pa.field("store_id", pa.int64(), nullable=False),
            pa.field("ingredient_id", pa.int64(), nullable=False),
            pa.field("wasted_at", TS, nullable=False),
            pa.field("quantity", pa.int32(), nullable=False),
            pa.field("reason", pa.string(), nullable=False),
            pa.field("created_at", TS, nullable=False),
            pa.field("updated_at", TS, nullable=False),
        ]
    ),
}


def recipe_rows() -> list[dict]:
    """Every recipe row: the first recipes from START, the changed ones from RECIPE_CHANGE."""
    rows = []
    for product in build_products():
        prefix = product.sku.split("-")[0]
        versions = [(START, RECIPES[prefix], REGISTERED_AT)]
        if prefix in CHANGED_RECIPES:
            versions.append((RECIPE_CHANGE, CHANGED_RECIPES[prefix], RECIPE_CHANGE_ANNOUNCED_AT))
        for effective_from, recipe, at in versions:
            for ingredient_id, quantity in sorted(recipe.items()):
                scale = 1.0 if ingredient_id == CUP else SIZE_FACTOR[product.size]
                rows.append(
                    {
                        "product_id": product.product_id,
                        "ingredient_id": ingredient_id,
                        "effective_from": effective_from,
                        "quantity": max(1, round(quantity * scale)),
                        "created_at": at,
                        "updated_at": at,
                    }
                )
    return rows


def recipe_use(landing: Path, recipes: list[dict]) -> dict[tuple[int, int, date], int]:
    """(store, ingredient, day) -> quantity used by the final completed sales of that day."""
    orders = (landing / "sales_order" / "*" / "*.parquet").as_posix()
    lines = (landing / "order_line" / "*" / "*.parquet").as_posix()
    with duckdb.connect() as con:
        con.execute(
            "create table recipe (product_id bigint, ingredient_id bigint, "
            "effective_from date, quantity integer)"
        )
        con.executemany(
            "insert into recipe values (?, ?, ?, ?)",
            [
                (r["product_id"], r["ingredient_id"], r["effective_from"], r["quantity"])
                for r in recipes
            ],
        )
        rows = con.execute(
            f"""
            with orders as (
                select * from read_parquet('{orders}', hive_partitioning = false)
                qualify row_number() over (
                    partition by order_id order by _load_date desc, updated_at desc) = 1
            ),
            lines as (
                select * from read_parquet('{lines}', hive_partitioning = false)
                qualify row_number() over (
                    partition by order_id, line_no order by _load_date desc, updated_at desc) = 1
            ),
            sold as (
                select o.store_id, cast(o.ordered_at as date) as day, l.product_id,
                    sum(l.quantity) as quantity
                from orders as o
                inner join lines as l on l.order_id = o.order_id
                where o.status = 'completed' and o.ordered_at >= date '{START}'
                group by all
            ),
            version as (
                select s.*, max(r.effective_from) as effective_from
                from sold as s
                inner join recipe as r
                    on r.product_id = s.product_id and r.effective_from <= s.day
                group by all
            )
            select v.store_id, r.ingredient_id, v.day, sum(v.quantity * r.quantity)
            from version as v
            inner join recipe as r
                on r.product_id = v.product_id and r.effective_from = v.effective_from
            group by all
            """
        ).fetchall()
    return {(store, ingredient, day): int(used) for store, ingredient, day, used in rows}


def unit_cost(ingredient: tuple, day: date, rng: np.random.Generator) -> Decimal:
    ingredient_id, *_, base, _ = ingredient
    factor = 1.0
    for moved, since, by in PRICE_MOVES:
        if moved == ingredient_id and day >= since:
            factor *= by
    noise = 1 + float(rng.uniform(-0.05, 0.05))
    return Decimal(str(round(base * factor * noise, 2)))


def simulate(landing: Path, seed: int) -> tuple[dict[str, list[dict]], dict[tuple, int]]:
    """Receipts, waste and counts per store and ingredient, from the sales of the same days.

    Also returns the hidden loss per (store, ingredient) up to its last count, which only the
    counts reveal.
    """
    rng = np.random.default_rng(seed)
    recipes = recipe_rows()
    use = recipe_use(landing, recipes)
    stores = sorted({store for store, _, _ in use})
    days = [START + timedelta(days=i) for i in range((END - START).days + 1)]
    deliveries = [d for d in days if d == START or d.weekday() in DELIVERY_WEEKDAYS]

    receipts, waste, counts, corrections = [], [], [], []
    lost: dict[tuple, int] = {}
    for store in stores:
        for ingredient in INGREDIENTS:
            ingredient_id, _, unit, pack, _, perishable = ingredient
            daily = [use.get((store, ingredient_id, d), 0) for d in days]
            shrink = float(rng.uniform(SHRINK_MIN, SHRINK_MAX))
            stock = hidden = 0
            for i, day in enumerate(days):
                if day in deliveries:
                    nxt = next((d for d in deliveries if d > day), END + timedelta(days=1))
                    need = COVER * sum(daily[i : i + (nxt - day).days]) - stock
                    if need > 0:
                        quantity = math.ceil(need / pack) * pack
                        at = datetime.combine(day, RECEIVED_AT)
                        receipt = {
                            "goods_receipt_id": 0,
                            "store_id": store,
                            "ingredient_id": ingredient_id,
                            "received_at": at,
                            "quantity": quantity,
                            "unit_cost": unit_cost(ingredient, day, rng),
                            "created_at": at,
                            "updated_at": at,
                        }
                        receipts.append(receipt)
                        stock += quantity
                        if rng.random() < CORRECTION_SHARE:
                            corrections.append((receipt, int(rng.integers(1, 4))))
                loss = max(0, min(int(rng.binomial(daily[i], shrink)), stock - daily[i]))
                hidden += loss
                stock -= daily[i] + loss
                if perishable and daily[i] and rng.random() < WASTE_DAY_SHARE:
                    if unit == "piece":
                        thrown = int(rng.integers(1, 3))
                    else:
                        thrown = max(1, round(daily[i] * float(rng.uniform(0.02, 0.08))))
                    nxt = next((d for d in deliveries if d > day), END + timedelta(days=1))
                    still_needed = sum(daily[i + 1 : i + (nxt - day).days]) * (1 + SHRINK_MAX)
                    if thrown <= stock - still_needed:
                        at = datetime.combine(day, WASTED_AT)
                        reason = "expired" if rng.random() < 0.8 else "spilled"
                        waste.append(
                            {
                                "waste_id": 0,
                                "store_id": store,
                                "ingredient_id": ingredient_id,
                                "wasted_at": at,
                                "quantity": thrown,
                                "reason": reason,
                                "created_at": at,
                                "updated_at": at,
                            }
                        )
                        stock -= thrown
                if stock < 0:
                    raise RuntimeError(f"stock went negative: store {store}, {ingredient}")
                if day.weekday() == COUNT_WEEKDAY:
                    at = datetime.combine(day, COUNTED_AT)
                    lost[store, ingredient_id] = hidden
                    counts.append(
                        {
                            "store_id": store,
                            "ingredient_id": ingredient_id,
                            "counted_at": at,
                            "counted_quantity": stock,
                            "created_at": at,
                            "updated_at": at,
                        }
                    )

    receipts.sort(key=lambda r: (r["received_at"], r["store_id"], r["ingredient_id"]))
    for i, receipt in enumerate(receipts, start=1):
        receipt["goods_receipt_id"] = i
    waste.sort(key=lambda w: (w["wasted_at"], w["store_id"], w["ingredient_id"]))
    for i, row in enumerate(waste, start=1):
        row["waste_id"] = i

    corrected = []
    for receipt, after in corrections:
        day = receipt["received_at"].date() + timedelta(days=after)
        if day <= END:
            at = datetime.combine(day, time(9, 0))
            fixed = unit_cost(INGREDIENTS[receipt["ingredient_id"] - 1], day, rng)
            corrected.append({**receipt, "unit_cost": fixed, "updated_at": at})

    ingredients = [
        {
            "ingredient_id": i,
            "ingredient_name": name,
            "unit": unit,
            "created_at": REGISTERED_AT,
            "updated_at": REGISTERED_AT,
        }
        for i, name, unit, *_ in INGREDIENTS
    ]
    tables = {
        "ingredient": ingredients,
        "recipe": recipes,
        "goods_receipt": receipts + corrected,
        "stock_count": counts,
        "waste": waste,
    }
    return tables, lost


def extend(landing: Path, seed: int, scale: str) -> None:
    continue_sales(landing, scale, END)
    tables, _ = simulate(landing, seed)
    for table, rows in tables.items():
        schema = SCHEMAS[table]
        by_day: dict[date, list[dict]] = {}
        for row in rows:
            by_day.setdefault(row["updated_at"].date(), []).append(row)
        for day, extract in sorted(by_day.items()):
            columns = {name: [r[name] for r in extract] for name in schema.names}
            write_extract(landing, table, day, schema, columns, "inventory")
