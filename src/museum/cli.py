"""Command line entry point: `uv run museum <command>`.

Every command is implemented; NOT_IMPLEMENTED stays for models that are not built.
"""

from __future__ import annotations

import argparse
import sys
from collections.abc import Sequence
from datetime import date
from pathlib import Path

from museum import __version__

MODELS = ("staging", "3nf", "kimball", "data_vault", "obt")
SCALES = ("small", "medium", "large")
NOT_IMPLEMENTED = 2


def _add_scale(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--scale", choices=SCALES, default="small", help="data size profile")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="museum",
        description="One coffee chain, four data models, measured side by side.",
    )
    parser.add_argument("--version", action="version", version=f"%(prog)s {__version__}")
    commands = parser.add_subparsers(dest="command", required=True, metavar="<command>")

    generate = commands.add_parser("generate", help="generate the simulated source data")
    _add_scale(generate)
    generate.add_argument("--seed", type=int, default=None, help="override the profile seed")
    generate.add_argument(
        "--data-dir", type=Path, default=Path("data"), help="where data/<scale>/landing goes"
    )
    generate.add_argument(
        "--workers", type=int, default=None, help="parallel processes (default: by scale)"
    )

    build = commands.add_parser("build", help="build staging and the data models")
    _add_scale(build)
    build.add_argument("--model", choices=MODELS, help="build only this model")
    build.add_argument("--data-dir", type=Path, default=Path("data"), help="root of data/<scale>")
    build.add_argument(
        "--as-of", type=date.fromisoformat, default=None, help="hide extracts after this date"
    )
    build.add_argument(
        "--full-refresh", action="store_true", help="rebuild incremental models from scratch"
    )

    verify = commands.add_parser("verify", help="check every model against the reference answers")
    _add_scale(verify)
    verify.add_argument("--model", choices=MODELS[1:], help="verify only this model")
    verify.add_argument("--question", help="verify only this question id, for example q01")
    verify.add_argument(
        "--hidden", action="store_true", help="check the hidden questions instead of the main ones"
    )
    verify.add_argument("--data-dir", type=Path, default=Path("data"), help="root of data/<scale>")

    bench = commands.add_parser("bench", help="run the metrics")
    _add_scale(bench)
    bench.add_argument("--model", choices=MODELS[1:], help="measure only this model")
    bench.add_argument(
        "--only",
        type=lambda value: [part.strip() for part in value.split(",") if part.strip()],
        default=None,
        help="comma-separated subset of: build, storage, code, complexity, timing, hidden",
    )
    bench.add_argument(
        "--days", type=int, default=7, help="daily incremental runs to time (default 7)"
    )
    bench.add_argument("--data-dir", type=Path, default=Path("data"), help="root of data/<scale>")

    challenge = commands.add_parser("challenge", help="run or inspect a challenge")
    challenge_commands = challenge.add_subparsers(dest="action", required=True, metavar="<action>")
    run = challenge_commands.add_parser("run", help="run a challenge on the models")
    run.add_argument("challenge_id", nargs="?")
    run.add_argument("--all", action="store_true", help="run every challenge, one after another")
    _add_scale(run)
    run.add_argument("--model", choices=MODELS[1:], help="run only this model's solution")
    run.add_argument("--data-dir", type=Path, default=Path("data"), help="root of data/<scale>")
    diff = challenge_commands.add_parser("diff", help="print a model's diff for a challenge")
    diff.add_argument("challenge_id")
    diff.add_argument("model", choices=[*MODELS[1:], "shared"])

    report = commands.add_parser("report", help="generate result tables and charts")
    _add_scale(report)
    report.add_argument("--data-dir", type=Path, default=Path("data"), help="root of data/<scale>")

    run_all = commands.add_parser("all", help="run everything in order")
    _add_scale(run_all)
    run_all.add_argument("--data-dir", type=Path, default=Path("data"), help="root of data/<scale>")

    return parser


def run_generate(args: argparse.Namespace) -> int:
    from museum.generator import generate, landing_root, load_profile, manifest_path

    profile = load_profile(args.scale, seed=args.seed)
    summary = generate(profile, args.data_dir, workers=args.workers)
    print(f"generated {summary.profile} (seed {summary.seed}, {summary.days} days)")
    print(f"  landing:  {landing_root(args.data_dir, profile)}")
    print(f"  manifest: {manifest_path(args.data_dir, profile)}")
    for table_name, rows in summary.rows.items():
        print(f"  {table_name:<16} {rows:>12,} rows")
    print(f"  took {summary.seconds} s with {summary.workers} worker(s)")
    return 0


def run_build(args: argparse.Namespace) -> int:
    from museum.warehouse import BuildError, Paths, build

    paths = Paths.for_scale(args.data_dir, args.scale)
    try:
        built = build(args.model, paths, as_of=args.as_of, full_refresh=args.full_refresh)
    except NotImplementedError as error:
        print(f"museum build: {error}", file=sys.stderr)
        return NOT_IMPLEMENTED
    except BuildError as error:
        print(f"museum build: {error}", file=sys.stderr)
        return 1
    print(f"built {', '.join(built)} for {args.scale} in {paths.warehouse}")
    return 0


def run_verify(args: argparse.Namespace) -> int:
    from museum.questions import discover_hidden
    from museum.questions.runner import render, verify
    from museum.warehouse import Paths

    paths = Paths.for_scale(args.data_dir, args.scale)
    questions = discover_hidden() if args.hidden else None
    verdicts = verify(paths, args.model, args.question, questions=questions)
    if not verdicts:
        print("museum verify: no answers to check", file=sys.stderr)
        return 1
    print(render(verdicts))
    failed = sum(not v.comparison.ok for v in verdicts)
    print()
    print(f"{len(verdicts) - failed} of {len(verdicts)} answers match the reference")
    return 1 if failed else 0


def run_bench(args: argparse.Namespace) -> int:
    from museum.metrics import bench
    from museum.warehouse import BUILT_MODELS, BuildError, Paths

    if args.model and args.model not in BUILT_MODELS:
        print(f"museum bench: model {args.model!r} is not implemented yet", file=sys.stderr)
        return NOT_IMPLEMENTED
    paths = Paths.for_scale(args.data_dir, args.scale)
    models = [args.model] if args.model else None
    try:
        written = bench(paths, args.scale, models, args.only, args.days)
    except (ValueError, FileNotFoundError, BuildError) as error:
        print(f"museum bench: {error}", file=sys.stderr)
        return 1
    for path in written:
        print(f"wrote {path}")
    return 0


def run_report(args: argparse.Namespace) -> int:
    from museum.report import report
    from museum.warehouse import Paths

    try:
        written = report(
            Paths.for_scale(args.data_dir, args.scale).results,
            challenges_dir=Path(args.data_dir) / args.scale / "challenges",
        )
    except (ValueError, FileNotFoundError) as error:
        print(f"museum report: {error}", file=sys.stderr)
        return 1
    for path in written:
        print(f"wrote {path}")
    return 0


def run_all(args: argparse.Namespace) -> int:
    """Generate, build every model that exists, verify, bench, report.

    Stops at the first failing step, so no metric is measured on a wrong answer.
    """
    common = ["--scale", args.scale, "--data-dir", str(args.data_dir)]
    steps = ("generate", "build", "verify", "bench", "report")
    for step in ([name, *common] for name in steps):
        code = main(step)
        if code != 0:
            return code
    return 0


def run_challenge(args: argparse.Namespace) -> int:
    from museum.challenges import ChallengeError, all_challenges, find
    from museum.challenges.run import model_diff
    from museum.warehouse import BuildError

    try:
        if args.action == "diff":
            print(model_diff(find(args.challenge_id), args.model), end="")
            return 0
        if args.all == bool(args.challenge_id):
            raise ChallengeError("name one challenge, or give --all")
        if not args.all:
            return _run_one(find(args.challenge_id), args)
    except (ChallengeError, BuildError, FileNotFoundError) as error:
        print(f"museum challenge {args.action}: {error}", file=sys.stderr)
        return 1
    failed = 0
    for challenge in all_challenges():
        if args.model and args.model not in challenge.models:
            continue
        try:
            failed += _run_one(challenge, args)
        except (ChallengeError, BuildError, FileNotFoundError) as error:
            print(f"museum challenge run {challenge.id}: {error}", file=sys.stderr)
            failed += 1
    return 1 if failed else 0


def _run_one(challenge, args: argparse.Namespace) -> int:
    """Run one challenge on its models; 1 if an answer is wrong. Errors are raised."""
    from museum.challenges import ChallengeError
    from museum.challenges.run import run, write

    models = [args.model] if args.model else challenge.models
    if not models:
        raise ChallengeError(f"{challenge.id} has no solutions yet")
    failed = 0
    for model in models:
        result = run(challenge, model, args.data_dir, args.scale)
        path = write(result, args.data_dir)
        wrong = [r for r in result["regression"] if not r["ok"]]
        failed += bool(wrong)
        diff = result["diff"]
        seconds = sum(step["wall_seconds"] for step in result["procedure"])
        print(
            f"{challenge.id} {model}: {diff['files_added']} added, "
            f"{diff['files_changed']} changed, {diff['files_deleted']} deleted files "
            f"(+{diff['lines_added']} -{diff['lines_removed']} lines); "
            f"procedure {seconds:.1f} s; "
            f"{len(result['regression']) - len(wrong)} of {len(result['regression'])} "
            f"answers correct; wrote {path}"
        )
        for r in wrong:
            print(f"  wrong: {r['question']} {r['layer'] or ''}".rstrip())
    return 1 if failed else 0


def main(argv: Sequence[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    if args.command == "generate":
        return run_generate(args)
    if args.command == "build":
        return run_build(args)
    if args.command == "verify":
        return run_verify(args)
    if args.command == "bench":
        return run_bench(args)
    if args.command == "report":
        return run_report(args)
    if args.command == "all":
        return run_all(args)
    if args.command == "challenge":
        return run_challenge(args)
    print(f"museum {args.command}: not implemented yet", file=sys.stderr)
    return NOT_IMPLEMENTED
