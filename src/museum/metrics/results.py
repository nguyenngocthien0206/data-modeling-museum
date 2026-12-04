"""Results files: one JSON per metric, all sharing the envelope in `results/schema.json`.

Every file carries the machine spec, tool versions and run settings, so a number never
travels without the conditions it was measured under.
"""

from __future__ import annotations

import ctypes
import json
import os
import platform
import sys
from datetime import UTC, datetime
from importlib import metadata
from pathlib import Path

SCHEMA_PATH = Path(__file__).resolve().parents[3] / "results" / "schema.json"
SCHEMA_VERSION = 2
PACKAGES = ("duckdb", "dbt-core", "dbt-duckdb", "sqlglot", "matplotlib", "data-modeling-museum")


def _ram_bytes() -> int | None:
    if sys.platform == "win32":

        class MemoryStatus(ctypes.Structure):
            _fields_ = [
                ("length", ctypes.c_ulong),
                ("load", ctypes.c_ulong),
                ("total_phys", ctypes.c_ulonglong),
                ("avail_phys", ctypes.c_ulonglong),
                ("total_page", ctypes.c_ulonglong),
                ("avail_page", ctypes.c_ulonglong),
                ("total_virtual", ctypes.c_ulonglong),
                ("avail_virtual", ctypes.c_ulonglong),
                ("avail_extended", ctypes.c_ulonglong),
            ]

        status = MemoryStatus(length=ctypes.sizeof(MemoryStatus))
        ok = ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(status))
        return int(status.total_phys) if ok else None
    try:
        return os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES")
    except (ValueError, OSError, AttributeError):
        return None


def _cpu_name() -> str:
    if sys.platform == "win32":
        import winreg

        try:
            key = r"HARDWARE\DESCRIPTION\System\CentralProcessor\0"
            with winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE, key) as handle:
                return str(winreg.QueryValueEx(handle, "ProcessorNameString")[0]).strip()
        except OSError:
            pass
    cpuinfo = Path("/proc/cpuinfo")
    if cpuinfo.exists():
        for line in cpuinfo.read_text(encoding="utf-8", errors="replace").splitlines():
            if line.startswith("model name"):
                return line.split(":", 1)[1].strip()
    return platform.processor() or platform.machine()


def environment(settings: dict | None = None) -> dict:
    ram = _ram_bytes()
    versions = {}
    for package in PACKAGES:
        try:
            versions[package] = metadata.version(package)
        except metadata.PackageNotFoundError:
            versions[package] = None
    return {
        "machine": {
            "cpu": _cpu_name(),
            "cores": os.cpu_count(),
            "ram_gb": round(ram / 2**30, 1) if ram else None,
            "os": platform.platform(),
            "python": platform.python_version(),
        },
        "versions": versions,
        "settings": settings or {},
    }


def write(
    results_dir: Path, metric: str, scale: str, records: list[dict], settings: dict | None = None
) -> Path:
    document = {
        "schema_version": SCHEMA_VERSION,
        "metric": metric,
        "scale": scale,
        "generated_at": datetime.now(UTC).isoformat(timespec="seconds"),
        "environment": environment(settings),
        "records": records,
    }
    problems = validate(document)
    if problems:
        raise ValueError(f"{metric} results do not follow the schema: {problems}")
    results_dir.mkdir(parents=True, exist_ok=True)
    path = results_dir / f"{metric}.json"
    path.write_text(json.dumps(document, indent=2, default=str) + "\n", encoding="utf-8")
    return path


def load_schema() -> dict:
    return json.loads(SCHEMA_PATH.read_text(encoding="utf-8"))


def validate(document: dict) -> list[str]:
    """Required keys of the envelope, the environment and each record, as the schema lists."""
    schema = load_schema()
    problems = [f"missing {key}" for key in schema["required"] if key not in document]
    if problems:
        return problems
    if document["schema_version"] != schema["properties"]["schema_version"]["const"]:
        problems.append(f"schema_version {document['schema_version']}")
    for key in schema["$defs"]["environment"]["required"]:
        if key not in document["environment"]:
            problems.append(f"environment is missing {key}")
    record_schema = schema["$defs"].get(document["metric"])
    if record_schema is None:
        return [*problems, f"unknown metric {document['metric']!r}"]
    for i, record in enumerate(document["records"]):
        missing = [key for key in record_schema["required"] if key not in record]
        if missing:
            problems.append(f"record {i} is missing {missing}")
    return problems


def read_all(results_dir: Path) -> dict[str, dict]:
    """Every results file in a folder, by metric name, checked against the schema."""
    documents = {}
    for path in sorted(results_dir.glob("*.json")):
        document = json.loads(path.read_text(encoding="utf-8"))
        problems = validate(document)
        if problems:
            raise ValueError(f"{path.name} does not follow the schema: {problems}")
        documents[document["metric"]] = document
    return documents
