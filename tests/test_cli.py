import subprocess
import sys

import pytest

from museum import cli

COMMANDS = ["generate", "build", "verify", "bench", "challenge", "report", "all"]


def test_help_lists_every_command(capsys):
    with pytest.raises(SystemExit) as exit_info:
        cli.main(["--help"])
    assert exit_info.value.code == 0
    out = capsys.readouterr().out
    for command in COMMANDS:
        assert command in out


def test_unknown_challenge_is_reported(capsys):
    assert cli.main(["challenge", "diff", "n9_nothing", "kimball"]) == 1
    assert "no challenge" in capsys.readouterr().err


def test_report_without_results_fails(tmp_path, capsys):
    assert cli.main(["report", "--data-dir", str(tmp_path)]) == 1
    assert "run `museum bench` first" in capsys.readouterr().err


def test_bench_rejects_an_unknown_metric(tmp_path, capsys):
    assert cli.main(["bench", "--only", "speed", "--data-dir", str(tmp_path)]) == 1
    assert "unknown metrics" in capsys.readouterr().err


def test_unknown_model_is_rejected():
    with pytest.raises(SystemExit) as exit_info:
        cli.main(["build", "--model", "snowflake_schema"])
    assert exit_info.value.code == 2


def test_module_entry_point_runs():
    result = subprocess.run(
        [sys.executable, "-m", "museum", "--help"], capture_output=True, text=True, check=False
    )
    assert result.returncode == 0
    assert "generate" in result.stdout


def test_challenge_run_needs_one_challenge_or_all(capsys):
    assert cli.main(["challenge", "run"]) == 1
    assert "name one challenge, or give --all" in capsys.readouterr().err
    assert cli.main(["challenge", "run", "g1_erasure", "--all"]) == 1


def test_challenge_run_all_runs_every_challenge_and_goes_on_after_an_error(
    monkeypatch, tmp_path, capsys
):
    from museum.challenges import ChallengeError

    ran = []

    def run_one(challenge, args):
        ran.append(challenge.id)
        if challenge.id == "hidden_h02":
            raise ChallengeError("broken on purpose")
        return 0

    monkeypatch.setattr(cli, "_run_one", run_one)
    assert cli.main(["challenge", "run", "--all", "--data-dir", str(tmp_path)]) == 1
    assert ran == [
        "g1_erasure",
        "hidden_h01",
        "hidden_h02",
        "hidden_h03",
        "n1_1_admin_merger",
        "n2_1_delivery_partner",
        "n2_2_inventory",
        "n2_3_app_events",
    ]
    assert "hidden_h02: broken on purpose" in capsys.readouterr().err

    ran.clear()
    assert cli.main(["challenge", "run", "--all", "--model", "kimball"]) == 0
    assert not [c for c in ran if c.startswith("hidden_")]
