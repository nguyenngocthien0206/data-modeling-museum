"""Overlays: a model's solution as new or changed files over the frozen repository.

A solution folder mirrors the repository: `models/`, `macros/` and `tests/` land in
`warehouse/`, `questions/` in `questions/`. `deleted.txt` lists files the solution removes,
one per line, with the same paths. Overlays hold whole files, so the real change is
measured here, line by line with difflib, not read off a pull request.
"""

from __future__ import annotations

import difflib
import shutil
from dataclasses import asdict, dataclass
from pathlib import Path

# Overlay folder -> where it lands, relative to the repository (or workspace) root.
TARGETS = {
    "models": "warehouse/models",
    "macros": "warehouse/macros",
    "tests": "warehouse/tests",
    "questions": "questions",
}


@dataclass(frozen=True)
class Change:
    path: str  # repository-relative target path
    kind: str  # added, changed or deleted
    lines_added: int
    lines_removed: int


@dataclass(frozen=True)
class DiffMetrics:
    files_added: int
    files_changed: int
    files_deleted: int
    dbt_models_touched: int
    question_files_touched: int
    lines_added: int
    lines_removed: int
    additive_share: float | None  # lines added over all changed lines

    def as_dict(self) -> dict:
        return asdict(self)


def _read_lines(path: Path) -> list[str]:
    return path.read_text(encoding="utf-8").replace("\r\n", "\n").splitlines(keepends=True)


def overlay_files(solution: Path) -> dict[str, Path]:
    """Target path -> overlay source file."""
    files = {}
    for folder, target in TARGETS.items():
        root = solution / folder
        if root.is_dir():
            for source in sorted(p for p in root.rglob("*") if p.is_file()):
                files[f"{target}/{source.relative_to(root).as_posix()}"] = source
    return files


def deleted_files(solution: Path) -> list[str]:
    listing = solution / "deleted.txt"
    if not listing.exists():
        return []
    deleted = []
    for line in listing.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            folder, _, rest = line.partition("/")
            if folder not in TARGETS:
                raise ValueError(f"deleted.txt: {line!r} must start with one of {list(TARGETS)}")
            deleted.append(f"{TARGETS[folder]}/{rest}")
    return deleted


def changes(solution: Path, base: Path) -> list[Change]:
    """Every file the overlay adds, changes or deletes, compared with `base`."""
    found = []
    for target, source in overlay_files(solution).items():
        original = base / target
        new = _read_lines(source)
        if not original.exists():
            found.append(Change(target, "added", len(new), 0))
            continue
        old = _read_lines(original)
        if old == new:
            continue
        added = removed = 0
        for line in difflib.unified_diff(old, new, n=0):
            if line.startswith("+") and not line.startswith("+++"):
                added += 1
            elif line.startswith("-") and not line.startswith("---"):
                removed += 1
        found.append(Change(target, "changed", added, removed))
    for target in deleted_files(solution):
        original = base / target
        if not original.exists():
            raise FileNotFoundError(f"deleted.txt names {target}, which does not exist")
        found.append(Change(target, "deleted", 0, len(_read_lines(original))))
    return found


def metrics(found: list[Change]) -> DiffMetrics:
    added = sum(c.lines_added for c in found)
    removed = sum(c.lines_removed for c in found)
    return DiffMetrics(
        files_added=sum(c.kind == "added" for c in found),
        files_changed=sum(c.kind == "changed" for c in found),
        files_deleted=sum(c.kind == "deleted" for c in found),
        dbt_models_touched=sum(
            c.path.startswith("warehouse/models/") and c.path.endswith(".sql") for c in found
        ),
        question_files_touched=sum(c.path.startswith("questions/") for c in found),
        lines_added=added,
        lines_removed=removed,
        additive_share=round(added / (added + removed), 4) if added + removed else None,
    )


def unified_diff(solution: Path, base: Path) -> str:
    """The logical diff for review (`museum challenge diff`)."""
    parts = []
    sources = overlay_files(solution)
    for change in changes(solution, base):
        old = _read_lines(base / change.path) if change.kind != "added" else []
        new = _read_lines(sources[change.path]) if change.kind != "deleted" else []
        parts.extend(
            difflib.unified_diff(old, new, fromfile=f"a/{change.path}", tofile=f"b/{change.path}")
        )
    return "".join(parts)


def apply(solution: Path, workspace: Path) -> None:
    """Copy the overlay into the workspace and remove the deleted files."""
    for target, source in overlay_files(solution).items():
        destination = workspace / target
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, destination)
    for target in deleted_files(solution):
        (workspace / target).unlink()
