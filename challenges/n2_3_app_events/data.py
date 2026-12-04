"""N2.3 data: the chain launches an ordering app on 2025-07-01 and logs every tap.

One new source table, `app_event`: view_menu (a product page), add_to_cart, remove_from_cart
and checkout, each with its session, device, store and time, and the member's id when the
user is logged in. The volume is about ten times the order lines of the same days.

- The app is a pre-order channel: about half of the completed takeaway orders of the POS
  (which keeps selling, `museum.challenges.extension`) were placed in the app. Their session
  adds exactly the order's lines, and the checkout carries the order id. Members buy logged
  in; guests buy anonymously.
- Other sessions only browse: they view, sometimes add and remove, and a few check out
  without an order (the payment failed).
- Members use one device, some two. They often browse logged out on their own device, so a
  member's anonymous sessions can only be found through the device (identity stitching).
- A few sessions are synced late: their events land on the next day's extract.

Ids are integers (the app's own session and device ids). Existing extracts are never
modified; only new load dates are written.
"""

from __future__ import annotations

from datetime import date, datetime, time, timedelta
from pathlib import Path

import duckdb
import numpy as np
import pyarrow as pa

from museum.challenges.extension import continue_sales, write_extract

START = date(2025, 7, 1)
END = date(2025, 9, 30)

EVENTS_PER_LINE = 10  # target event volume, relative to the order lines of the same days
APP_ORDER_SHARE = 0.5  # completed takeaway orders placed in the app
MEMBER_SESSION_SHARE = 0.6  # browsing sessions by members (the rest by guests)
LOGGED_IN_SHARE = 0.5  # browsing sessions of a member that are logged in
SECOND_DEVICE_SHARE = 0.2  # members with two devices
HOME_STORE_SHARE = 0.8  # member sessions at the store the member buys at most
VIEWS = 2.5  # mean views per browsing session, on top of the first one
ADDS = 0.7  # mean adds per browsing session
REMOVE_SHARE = 0.35  # adds removed again
FAILED_CHECKOUT_SHARE = 0.25  # browsing sessions with a cart that check out without an order
EXTRA_ITEM_SHARE = 0.2  # buying sessions that add and remove one more item
LATE_SESSION_SHARE = 0.03  # sessions synced on the next day

EVENT_TYPES = np.array(["view_menu", "add_to_cart", "remove_from_cart", "checkout"])
VIEW, ADD, REMOVE, CHECKOUT = range(4)

SCHEMA = pa.schema(
    [
        pa.field("event_id", pa.int64(), nullable=False),
        pa.field("session_id", pa.int64(), nullable=False),
        pa.field("device_id", pa.int64(), nullable=False),
        pa.field("customer_id", pa.int64()),
        pa.field("event_type", pa.string(), nullable=False),
        pa.field("store_id", pa.int64(), nullable=False),
        pa.field("product_id", pa.int64()),
        pa.field("quantity", pa.int32()),
        pa.field("order_id", pa.int64()),
        pa.field("event_at", pa.timestamp("us"), nullable=False),
        pa.field("received_at", pa.timestamp("us"), nullable=False),
    ]
)


def _sales(landing: Path) -> dict[str, np.ndarray]:
    """Final versions of the orders and lines from START, plus members and product weights."""
    orders = (landing / "sales_order" / "*" / "*.parquet").as_posix()
    lines = (landing / "order_line" / "*" / "*.parquet").as_posix()
    customers = (landing / "customer" / "*" / "*.parquet").as_posix()
    with duckdb.connect() as con:
        con.execute(
            f"""
            create table orders as
            select order_id, store_id, customer_id, channel_code, status, ordered_at
            from read_parquet('{orders}', hive_partitioning = false)
            where ordered_at >= date '{START}'
            qualify row_number() over (
                partition by order_id order by _load_date desc, updated_at desc) = 1;
            create table lines as
            select l.order_id, l.line_no, l.product_id, l.quantity
            from read_parquet('{lines}', hive_partitioning = false) as l
            semi join orders as o on o.order_id = l.order_id
            qualify row_number() over (
                partition by l.order_id, l.line_no order by l._load_date desc, l.updated_at desc
            ) = 1;
            """
        )

        def arrays(sql: str) -> list[np.ndarray]:
            return [np.asarray(c) for c in zip(*con.execute(sql).fetchall(), strict=True)]

        o = arrays(
            """select order_id, store_id, coalesce(customer_id, -1),
                      channel_code = 'takeaway' and status = 'completed',
                      epoch_us(ordered_at)
               from orders order by order_id"""
        )
        li = arrays("select order_id, product_id, quantity from lines order by order_id, line_no")
        products = arrays("select product_id, count(*) from lines group by 1 order by 1")
        members = arrays(
            f"""select distinct customer_id
                from read_parquet('{customers}', hive_partitioning = false) order by 1"""
        )[0]
        usual = arrays(
            """select customer_id, store_id from (
                   select customer_id, store_id, count(*) as n from orders
                   where customer_id is not null group by all
               )
               qualify row_number() over (partition by customer_id order by n desc, store_id) = 1
               order by 1"""
        )
    return {
        "order_id": o[0],
        "order_store": o[1],
        "order_customer": o[2],
        "order_is_app_candidate": o[3].astype(bool),
        "order_at": o[4].astype(np.int64),
        "line_order": li[0],
        "line_product": li[1],
        "line_quantity": li[2].astype(np.int64),
        "product_id": products[0],
        "product_weight": products[1] / products[1].sum(),
        "members": members,
        "usual_customer": usual[0],
        "usual_store": usual[1],
    }


def simulate(landing: Path, seed: int) -> dict[str, np.ndarray]:
    """Every event as column arrays, ordered by event_id; also `load_day` per event."""
    rng = np.random.default_rng(seed)
    s = _sales(landing)
    stores = np.unique(s["order_store"])
    members = s["members"]

    # Devices: one per member, a second one for some; guests get a new device per session.
    devices_per_member = 1 + (rng.random(len(members)) < SECOND_DEVICE_SHARE)
    first_device = np.concatenate([[1], 1 + np.cumsum(devices_per_member)[:-1]])
    next_device = int(devices_per_member.sum()) + 1
    member_index = {int(m): i for i, m in enumerate(members)}

    def member_device(member_idx: np.ndarray) -> np.ndarray:
        second = rng.random(len(member_idx)) < 0.5
        has_two = devices_per_member[member_idx] == 2
        return first_device[member_idx] + (second & has_two)

    usual_store = dict(zip(s["usual_customer"].tolist(), s["usual_store"].tolist(), strict=True))

    # Buying sessions: one per app order.
    app = s["order_is_app_candidate"] & (rng.random(len(s["order_id"])) < APP_ORDER_SHARE)
    buy_order = s["order_id"][app]
    buy_customer = s["order_customer"][app]
    buy_store = s["order_store"][app]
    buy_end = s["order_at"][app] - rng.integers(20, 180, size=app.sum()) * 1_000_000
    is_member = buy_customer >= 0
    buy_device = np.empty(len(buy_order), dtype=np.int64)
    buy_device[is_member] = member_device(
        np.array([member_index[int(c)] for c in buy_customer[is_member]], dtype=np.int64)
    )
    n_guest = int((~is_member).sum())
    buy_device[~is_member] = np.arange(next_device, next_device + n_guest)
    next_device += n_guest
    line_start = np.searchsorted(s["line_order"], buy_order, side="left")
    line_end = np.searchsorted(s["line_order"], buy_order, side="right")
    buy_lines = line_end - line_start
    buy_extra = (rng.random(len(buy_order)) < EXTRA_ITEM_SHARE).astype(np.int64)
    buy_views = rng.poisson(2.0, size=len(buy_order))

    # Browsing sessions, as many as needed to reach the target volume.
    target = EVENTS_PER_LINE * len(s["line_order"])
    buy_events = int((buy_views + buy_lines + 2 * buy_extra + 1).sum())
    mean_browse = 1 + VIEWS + ADDS * (1 + REMOVE_SHARE) + 0.1
    n_browse = max(0, round((target - buy_events) / mean_browse))
    by_member = rng.random(n_browse) < MEMBER_SESSION_SHARE
    browse_member_idx = rng.integers(0, len(members), size=n_browse)
    browse_customer = np.where(by_member, members[browse_member_idx], -1)
    browse_device = np.empty(n_browse, dtype=np.int64)
    browse_device[by_member] = member_device(browse_member_idx[by_member])
    n_guest = int((~by_member).sum())
    browse_device[~by_member] = np.arange(next_device, next_device + n_guest)
    logged_in = by_member & (rng.random(n_browse) < LOGGED_IN_SHARE)
    random_store = stores[rng.integers(0, len(stores), size=n_browse)]
    home = np.array([usual_store.get(int(c), -1) for c in browse_customer], dtype=np.int64)
    at_home = by_member & (home >= 0) & (rng.random(n_browse) < HOME_STORE_SHARE)
    browse_store = np.where(at_home, home, random_store)
    days = (END - START).days + 1
    epoch_start = int((datetime.combine(START, time(6, 0)) - datetime(1970, 1, 1)).total_seconds())
    browse_start = (
        epoch_start
        + rng.integers(0, days, size=n_browse) * 86_400
        + rng.integers(0, 16 * 3600, size=n_browse)
    ) * 1_000_000
    browse_views = 1 + rng.poisson(VIEWS, size=n_browse)
    browse_adds = rng.poisson(ADDS, size=n_browse)
    browse_removes = rng.binomial(browse_adds, REMOVE_SHARE)
    has_cart = browse_adds > browse_removes
    browse_checkout = (has_cart & (rng.random(n_browse) < FAILED_CHECKOUT_SHARE)).astype(np.int64)

    # All sessions: buying first, then browsing.
    n_buy = len(buy_order)
    session_customer = np.concatenate([buy_customer, np.where(logged_in, browse_customer, -1)])
    session_device = np.concatenate([buy_device, browse_device])
    session_store = np.concatenate([buy_store, browse_store])
    views = np.concatenate([buy_views, browse_views])
    adds = np.concatenate([buy_lines + buy_extra, browse_adds])
    removes = np.concatenate([buy_extra, browse_removes])
    checkouts = np.concatenate([np.ones(n_buy, dtype=np.int64), browse_checkout])
    session_order = np.concatenate([buy_order, np.full(n_browse, -1)])
    counts = views + adds + removes + checkouts
    n_sessions = len(counts)

    session = np.repeat(np.arange(n_sessions), counts)
    offset = np.concatenate([[0], np.cumsum(counts)[:-1]])
    pos = np.arange(len(session)) - offset[session]
    v, a, r = views[session], adds[session], removes[session]
    kind = np.select([pos < v, pos < v + a, pos < v + a + r], [VIEW, ADD, REMOVE], CHECKOUT)

    n_events = len(session)
    product = s["product_id"][
        rng.choice(len(s["product_id"]), size=n_events, p=s["product_weight"])
    ]
    quantity = np.where(kind == ADD, 1 + (rng.random(n_events) < 0.15), 0).astype(np.int64)
    # A buying session adds the order's lines, after one extra item if it has one.
    buying = session < n_buy
    add_no = pos - v
    extra = np.concatenate([buy_extra, np.zeros(n_browse, dtype=np.int64)])[session]
    order_line = buying & (kind == ADD) & (add_no >= extra)
    idx = np.concatenate([line_start, np.zeros(n_browse, dtype=np.int64)])[session]
    line_index = idx + add_no - extra
    product[order_line] = s["line_product"][line_index[order_line]]
    quantity[order_line] = s["line_quantity"][line_index[order_line]]
    # A removal takes back the j-th add of its session.
    removing = kind == REMOVE
    target_add = offset[session] + v + (pos - v - a)
    product[removing] = product[target_add[removing]]
    quantity[removing] = quantity[target_add[removing]]

    # Times: a few seconds to a minute between taps. Buying sessions end at the checkout.
    gap = rng.integers(5, 60, size=n_events) * 1_000_000
    gap[pos == 0] = 0
    elapsed = np.cumsum(gap)
    elapsed -= elapsed[offset][session]
    length = elapsed[offset + counts - 1]
    start = np.concatenate([buy_end - length[:n_buy], browse_start])
    event_at = start[session] + elapsed

    late = rng.random(n_sessions) < LATE_SESSION_SHARE
    day_us = 86_400 * 1_000_000
    epoch_day = event_at // day_us
    end_day = (END - date(1970, 1, 1)).days
    is_late = late[session] & (epoch_day < end_day)
    lag = rng.integers(1, 30, size=n_events) * 1_000_000
    received_at = np.where(
        is_late, (epoch_day + 1) * day_us + 8 * 3600 * 1_000_000 + lag, event_at + lag
    )

    order = np.lexsort((pos, session, event_at))
    has_product = kind != CHECKOUT
    return {
        "event_id": np.arange(1, n_events + 1),
        "session_id": (session + 1)[order],
        "device_id": session_device[session][order],
        "customer_id": session_customer[session][order],
        "event_type": kind[order],
        "store_id": session_store[session][order],
        "product_id": np.where(has_product, product, -1)[order],
        "quantity": np.where(kind == ADD, quantity, np.where(removing, quantity, -1))[order],
        "order_id": np.where(kind == CHECKOUT, session_order[session], -1)[order],
        "event_at": event_at[order],
        "received_at": received_at[order],
        "load_day": (received_at // day_us)[order],
    }


def _columns(events: dict[str, np.ndarray], rows: slice) -> dict[str, pa.Array]:
    def nullable(name: str, kind) -> pa.Array:
        values = events[name][rows]
        return pa.array(values, type=kind, mask=values < 0)

    columns = {
        "event_id": pa.array(events["event_id"][rows], type=pa.int64()),
        "session_id": pa.array(events["session_id"][rows], type=pa.int64()),
        "device_id": pa.array(events["device_id"][rows], type=pa.int64()),
        "customer_id": nullable("customer_id", pa.int64()),
        "event_type": pa.array(EVENT_TYPES[events["event_type"][rows]], type=pa.string()),
        "store_id": pa.array(events["store_id"][rows], type=pa.int64()),
        "product_id": nullable("product_id", pa.int64()),
        "quantity": nullable("quantity", pa.int32()),
        "order_id": nullable("order_id", pa.int64()),
        "event_at": pa.array(events["event_at"][rows], type=pa.timestamp("us")),
        "received_at": pa.array(events["received_at"][rows], type=pa.timestamp("us")),
    }
    return columns


def extend(landing: Path, seed: int, scale: str) -> None:
    continue_sales(landing, scale, END)
    events = simulate(landing, seed)
    by_day = np.argsort(events["load_day"], kind="stable")
    events = {name: values[by_day] for name, values in events.items()}
    days, first = np.unique(events["load_day"], return_index=True)
    bounds = [*first.tolist(), len(events["load_day"])]
    for day, lo, hi in zip(days.tolist(), bounds[:-1], bounds[1:], strict=True):
        load_date = date(1970, 1, 1) + timedelta(days=day)
        columns = _columns(events, slice(lo, hi))
        write_extract(landing, "app_event", load_date, SCHEMA, columns, "app")
