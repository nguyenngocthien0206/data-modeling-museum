"""Code size per model (design 9.5).

- Hand-written: non-blank, non-comment lines of the model's SQL and YAML, its singular
  tests and its own macros (`macros/<model>/`). This approximates authoring effort.
- Framework: shared macro libraries written for a model family, counted apart, so a
  macro-heavy model is neither punished nor flattered (design 12.6).
- Compiled: non-blank lines of the model SQL dbt compiled, which is what someone reads
  when debugging. Generic tests compiled from YAML are left out.
"""

from __future__ import annotations

import re
from pathlib import Path

from museum.warehouse import PROJECT_DIR

# Model id -> macro folders that are a framework rather than this model's own code.
FRAMEWORK_MACROS = {"data_vault": ("data_vault",)}
SQL_BLOCK_COMMENT = re.compile(r"/\*.*?\*/|\{#.*?#\}", re.DOTALL)


def code_lines(path: Path) -> int:
    """Non-blank lines that are not only a comment."""
    text = path.read_text(encoding="utf-8")
    if path.suffix == ".sql":
        text = SQL_BLOCK_COMMENT.sub("", text)
        marker = "--"
    else:
        marker = "#"
    return sum(
        1 for line in text.splitlines() if line.strip() and not line.strip().startswith(marker)
    )


def _files(folder: Path, suffixes: tuple[str, ...]) -> list[Path]:
    if not folder.is_dir():
        return []
    return sorted(p for p in folder.rglob("*") if p.is_file() and p.suffix in suffixes)


def measure(model: str, project_dir: Path = PROJECT_DIR, compiled_dir: Path | None = None) -> dict:
    """`compiled_dir` is dbt's `target/compiled/<project name>`; None means not compiled yet."""
    models = _files(project_dir / "models" / model, (".sql", ".yml", ".yaml"))
    tests = _files(project_dir / "tests" / model, (".sql", ".yml", ".yaml"))
    framework_folders = FRAMEWORK_MACROS.get(model, ())
    own_macros = (
        [] if model in framework_folders else _files(project_dir / "macros" / model, (".sql",))
    )
    framework = [
        path
        for folder in framework_folders
        for path in _files(project_dir / "macros" / folder, (".sql",))
    ]
    sql = [p for p in [*models, *tests] if p.suffix == ".sql"]
    yaml = [p for p in [*models, *tests] if p.suffix != ".sql"]

    compiled_lines = None
    compiled_models = compiled_dir / "models" / model if compiled_dir else None
    if compiled_models and compiled_models.is_dir():
        compiled = [
            p
            for p in _files(compiled_models, (".sql",))
            if not any(part.endswith((".yml", ".yaml")) for part in p.parts)
        ]
        compiled_lines = sum(
            1
            for p in compiled
            for line in p.read_text(encoding="utf-8").splitlines()
            if line.strip()
        )

    return {
        "model": model,
        "dbt_models": sum(1 for p in models if p.suffix == ".sql"),
        "files": len(models) + len(tests) + len(own_macros) + len(framework),
        "handwritten_sql": sum(code_lines(p) for p in sql),
        "handwritten_yaml": sum(code_lines(p) for p in yaml),
        "handwritten_macros": sum(code_lines(p) for p in own_macros),
        "framework_lines": sum(code_lines(p) for p in framework),
        "compiled_lines": compiled_lines,
    }
