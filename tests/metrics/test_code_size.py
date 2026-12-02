"""Code size on a small fixture project: hand-written, framework and compiled lines apart."""

from pathlib import Path

from museum.metrics.code_size import code_lines, measure


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def make_project(root: Path) -> tuple[Path, Path]:
    project = root / "warehouse"
    write(
        project / "models/kimball/dim_a.sql",
        "-- a comment line\n\n{# a jinja\n comment #}\nselect 1 as id\n/* block\n comment */\n",
    )
    write(project / "models/kimball/fct_b.sql", "select *\nfrom {{ ref('dim_a') }}\n")
    write(
        project / "models/kimball/_kimball.yml",
        "# comment\nversion: 2\n\nmodels:\n  - name: dim_a\n",
    )
    write(project / "tests/kimball/check.sql", "select 1\nwhere false\n")
    write(project / "macros/kimball/helper.sql", "{% macro x() %}\n1\n{% endmacro %}\n")
    write(project / "models/data_vault/hub_a.sql", "{{ hub('a') }}\n")
    write(project / "macros/data_vault/hub.sql", "{% macro hub(x) %}\nselect 1\n\n{% endmacro %}\n")
    compiled = root / "target/compiled/museum"
    write(compiled / "models/kimball/dim_a.sql", "select 1 as id\n\n")
    write(compiled / "models/kimball/fct_b.sql", "select *\nfrom kimball.main.dim_a\n")
    # A generic test compiled from YAML is not model code.
    write(compiled / "models/kimball/_kimball.yml/not_null_dim_a_id.sql", "select\n1\n2\n")
    write(compiled / "models/data_vault/hub_a.sql", "select\n  1\nfrom staging\n")
    return project, compiled


def test_comment_and_blank_lines_are_not_code(tmp_path):
    project, _ = make_project(tmp_path)
    assert code_lines(project / "models/kimball/dim_a.sql") == 1
    assert code_lines(project / "models/kimball/_kimball.yml") == 3


def test_handwritten_and_compiled_lines(tmp_path):
    project, compiled = make_project(tmp_path)
    assert measure("kimball", project, compiled) == {
        "model": "kimball",
        "dbt_models": 2,
        "files": 5,
        "handwritten_sql": 5,
        "handwritten_yaml": 3,
        "handwritten_macros": 3,
        "framework_lines": 0,
        "compiled_lines": 3,
    }


def test_data_vault_macros_count_as_framework(tmp_path):
    project, compiled = make_project(tmp_path)
    result = measure("data_vault", project, compiled)
    assert result["handwritten_sql"] == 1
    assert result["handwritten_macros"] == 0
    assert result["framework_lines"] == 3
    assert result["compiled_lines"] == 3


def test_not_compiled_yet(tmp_path):
    project, _ = make_project(tmp_path)
    assert measure("kimball", project, None)["compiled_lines"] is None
    assert measure("kimball", project, tmp_path / "missing")["compiled_lines"] is None
