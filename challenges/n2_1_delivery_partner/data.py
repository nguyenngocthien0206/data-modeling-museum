"""N2.1 data: a delivery partner app becomes a new source from 2025-07-01.

The partner has its own customer system and ids. About 40 percent of its customers are
members of the chain (the same phone number, written the partner's way: +84 and spaces);
about a third of those carry a different name or email than the member system. The partner
sends three tables daily: partner_customer, partner_order and partner_order_line (products
by SKU, at the menu price). A few orders are cancelled, some of them a day or two later.
The chain registers the new channel `delivery` in its own channel table, and the POS keeps
selling over the same three months (`museum.challenges.extension`).

Existing extracts are never modified; only new load dates are written.
"""

from __future__ import annotations

from datetime import date, datetime, timedelta
from pathlib import Path

import numpy as np
import pyarrow as pa

from museum.challenges.extension import continue_sales, latest_rows, write_extract
from museum.generator import load_profile
from museum.generator.landing import LandingWriter

START = date(2025, 7, 1)
END = date(2025, 9, 30)
REGISTERED_AT = datetime(2025, 7, 1, 0, 0)

CUSTOMERS_PER_MEMBER = 0.4  # partner customers, relative to the chain's members
MATCH_SHARE = 0.4  # partner customers who are members
CONFLICT_SHARE = 1 / 3  # matched customers whose name or email differs
ORDERS_PER_STORE_DAY_SHARE = 0.15  # partner orders per store day, relative to POS orders
CANCEL_SHARE = 0.05  # cancelled when placed
LATE_CANCEL_SHARE = 0.03  # completed first, cancelled one or two days later

TS = pa.timestamp("us")
CUSTOMER = pa.schema(
    [
        pa.field("partner_customer_id", pa.string(), nullable=False),
        pa.field("full_name", pa.string(), nullable=False),
        pa.field("phone", pa.string(), nullable=False),
        pa.field("email", pa.string()),
        pa.field("signed_up_at", TS, nullable=False),
        pa.field("created_at", TS, nullable=False),
        pa.field("updated_at", TS, nullable=False),
    ]
)
ORDER = pa.schema(
    [
        pa.field("partner_order_id", pa.string(), nullable=False),
        pa.field("partner_customer_id", pa.string(), nullable=False),
        pa.field("store_id", pa.int64(), nullable=False),
        pa.field("ordered_at", TS, nullable=False),
        pa.field("status", pa.string(), nullable=False),
        pa.field("created_at", TS, nullable=False),
        pa.field("updated_at", TS, nullable=False),
    ]
)
LINE = pa.schema(
    [
        pa.field("partner_order_id", pa.string(), nullable=False),
        pa.field("line_no", pa.int32(), nullable=False),
        pa.field("sku", pa.string(), nullable=False),
        pa.field("quantity", pa.int32(), nullable=False),
        pa.field("unit_price", pa.int64(), nullable=False),
        pa.field("line_amount", pa.int64(), nullable=False),
        pa.field("created_at", TS, nullable=False),
        pa.field("updated_at", TS, nullable=False),
    ]
)


def partner_phone(phone: str) -> str:
    """0912345678 as the partner writes it: +84 912 345 678."""
    return f"+84 {phone[1:4]} {phone[4:7]} {phone[7:]}"


def _columns(rows: list[dict], schema: pa.Schema) -> dict:
    return {name: [r[name] for r in rows] for name in schema.names}


def build_customers(members: list[dict], n: int, rng: np.random.Generator) -> list[dict]:
    days = (END - START).days + 1
    member_phones = {m["phone"] for m in members}
    matched = rng.choice(len(members), size=round(n * MATCH_SHARE), replace=False)
    rows = []
    for i in range(n):
        signed_up = datetime.combine(
            START + timedelta(days=int(rng.integers(0, days))), datetime.min.time()
        ) + timedelta(seconds=int(rng.integers(8 * 3600, 22 * 3600)))
        if i < len(matched):
            member = members[int(matched[i])]
            name, email = member["full_name"], member["email"]
            if rng.random() < CONFLICT_SHARE:
                if rng.random() < 0.5:
                    name = name.split()[-1]  # the partner only kept the given name
                else:
                    email = f"dp{i:06d}@example.com"
            phone = partner_phone(member["phone"])
        else:
            donor, other = (
                members[int(rng.integers(len(members)))],
                members[int(rng.integers(len(members)))],
            )
            name = " ".join([donor["full_name"].split()[0], other["full_name"].split()[-1]])
            email = f"dp{i:06d}@example.com" if rng.random() < 0.7 else None
            while True:
                number = f"09{int(rng.integers(0, 10**8)):08d}"
                if number not in member_phones:
                    member_phones.add(number)
                    break
            phone = partner_phone(number)
        rows.append(
            {
                "partner_customer_id": f"DP{i + 1:06d}",
                "full_name": name,
                "phone": phone,
                "email": email,
                "signed_up_at": signed_up,
                "created_at": signed_up,
                "updated_at": signed_up,
            }
        )
    return rows


def extend(landing: Path, seed: int, scale: str) -> None:
    continue_sales(landing, scale, END)
    LandingWriter(landing).write(
        "channel",
        START,
        {
            "channel_code": ["delivery"],
            "channel_name": ["Giao hàng"],
            "created_at": [REGISTERED_AT],
            "updated_at": [REGISTERED_AT],
        },
        part="partner",
    )

    rng = np.random.default_rng(seed)
    profile = load_profile(scale)
    members = latest_rows(landing, "customer", "customer_id")
    stores = [s for s in latest_rows(landing, "store", "store_id") if s["status"] == "open"]
    menu = [p for p in latest_rows(landing, "product", "product_id") if p["is_active"]]
    customers = build_customers(members, round(profile.members * CUSTOMERS_PER_MEMBER), rng)

    by_day: dict[date, dict[str, list]] = {}

    def day_bucket(day: date) -> dict[str, list]:
        return by_day.setdefault(day, {"customer": [], "order": [], "line": []})

    for c in customers:
        day_bucket(c["signed_up_at"].date())["customer"].append(c)

    signed_up = sorted(customers, key=lambda c: c["signed_up_at"])
    sequence = 0
    day = START
    while day <= END:
        open_at = datetime.combine(day, datetime.min.time())
        eligible = [c for c in signed_up if c["signed_up_at"] < open_at]
        expected = len(stores) * profile.orders_per_store_day * ORDERS_PER_STORE_DAY_SHARE
        for _ in range(int(rng.poisson(expected)) if eligible else 0):
            sequence += 1
            order_id = f"DPO{sequence:07d}"
            customer = eligible[int(rng.integers(len(eligible)))]
            store = stores[int(rng.integers(len(stores)))]
            at = open_at + timedelta(seconds=int(rng.integers(9 * 3600, 22 * 3600)))
            cancelled = rng.random() < CANCEL_SHARE
            order = {
                "partner_order_id": order_id,
                "partner_customer_id": customer["partner_customer_id"],
                "store_id": store["store_id"],
                "ordered_at": at,
                "status": "cancelled" if cancelled else "completed",
                "created_at": at,
                "updated_at": at,
            }
            day_bucket(day)["order"].append(order)
            for line_no, k in enumerate(
                rng.choice(len(menu), size=int(rng.integers(1, 4)), replace=False), start=1
            ):
                product, quantity = menu[int(k)], int(rng.integers(1, 3))
                day_bucket(day)["line"].append(
                    {
                        "partner_order_id": order_id,
                        "line_no": line_no,
                        "sku": product["sku"],
                        "quantity": quantity,
                        "unit_price": product["list_price"],
                        "line_amount": quantity * product["list_price"],
                        "created_at": at,
                        "updated_at": at,
                    }
                )
            if not cancelled and rng.random() < LATE_CANCEL_SHARE:
                later = day + timedelta(days=int(rng.integers(1, 3)))
                if later <= END:
                    when = datetime.combine(later, datetime.min.time()) + timedelta(hours=10)
                    day_bucket(later)["order"].append(
                        {**order, "status": "cancelled", "updated_at": when}
                    )
        day += timedelta(days=1)

    for load_day, bucket in sorted(by_day.items()):
        write_extract(
            landing,
            "partner_customer",
            load_day,
            CUSTOMER,
            _columns(bucket["customer"], CUSTOMER),
            "partner",
        )
        write_extract(
            landing, "partner_order", load_day, ORDER, _columns(bucket["order"], ORDER), "partner"
        )
        write_extract(
            landing, "partner_order_line", load_day, LINE, _columns(bucket["line"], LINE), "partner"
        )
