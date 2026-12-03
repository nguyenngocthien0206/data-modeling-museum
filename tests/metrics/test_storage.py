"""Storage does not depend on build history: rebuilding a model leaves its size unchanged."""

import shutil

from museum.metrics import storage
from museum.warehouse import Paths, run_dbt


def test_rebuilding_a_model_does_not_change_its_storage(small_kimball, tmp_path):
    shutil.copytree(small_kimball.warehouse, tmp_path / "warehouse")
    paths = Paths(landing=small_kimball.landing, warehouse=tmp_path / "warehouse")

    before = storage.measure("kimball", paths)
    for _ in range(2):
        run_dbt(["run", "--select", "path:models/kimball", "--full-refresh"], paths)
    after = storage.measure("kimball", paths)

    assert after["file_bytes"] == before["file_bytes"]
    assert after["layers"] == before["layers"]
    # The raw file is what grows: freed blocks stay in it.
    assert after["raw_file_bytes"] >= before["raw_file_bytes"]
    assert after["free_blocks"] > 0
    for record in (before, after):
        assert 0 < record["file_bytes"] <= record["raw_file_bytes"]
