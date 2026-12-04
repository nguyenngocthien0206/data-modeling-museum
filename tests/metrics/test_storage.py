"""Storage hardly depends on build history: rebuilding a model moves it by at most one block."""

import shutil

from museum.metrics import storage
from museum.warehouse import Paths, run_dbt


def test_rebuilding_a_model_moves_storage_by_at_most_one_block(small_kimball, tmp_path):
    """The compact size is stable to one block; the raw file is what grows with rebuilds.

    A byte-exact comparison is wrong: dbt builds in parallel, so a rebuilt table's row order,
    and with it the compressed size, can change slightly (one block on another machine).
    """
    shutil.copytree(small_kimball.warehouse, tmp_path / "warehouse")
    paths = Paths(landing=small_kimball.landing, warehouse=tmp_path / "warehouse")

    before = storage.measure("kimball", paths)
    for _ in range(2):
        run_dbt(["run", "--select", "path:models/kimball", "--full-refresh"], paths)
    after = storage.measure("kimball", paths)

    block = before["block_size"]
    assert abs(after["file_bytes"] - before["file_bytes"]) <= block
    assert after["layers"] == before["layers"]
    # The raw file is what grows: freed blocks stay in it.
    assert after["raw_file_bytes"] >= before["raw_file_bytes"]
    assert after["free_blocks"] > 0
    for record in (before, after):
        assert 0 < record["file_bytes"] <= record["raw_file_bytes"]
