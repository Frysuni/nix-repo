#!/usr/bin/env python3
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

from build import smoke
from update import CATALOG, read, write

WARNING = re.compile(r"(?i)\b\w*warning\b(?:\s*[:*\]]|[ \t]+\d{4}-\d\d-\d\d\b)")


def check_warnings(log):
    if any(WARNING.search(line) for line in log.splitlines()):
        raise ValueError("Installation or runtime emitted a warning")


def verify_package(tree, entry):
    name = entry["name"]
    archive = "archive" in entry
    if not archive and os.environ.get("CACHE_DEPLOYED") != "true":
        raise ValueError("Public cache index deployment failed")

    command = [
        "nix", "build", f"path:{tree}#{name}^*", "--no-link", "--json",
        "--no-update-lock-file", "--print-build-logs",
    ]
    if archive:
        command.extend(["--option", "experimental-features", "nix-command flakes"])
    result = subprocess.run(command, text=True, capture_output=True)
    if result.returncode:
        print(result.stderr, end="", file=sys.stderr)
        check_warnings(result.stderr)
        time.sleep(15)
        result = subprocess.run(command, text=True, capture_output=True)

    print(result.stderr, end="", file=sys.stderr)
    result.check_returncode()
    check_warnings(result.stderr)
    outputs = json.loads(result.stdout)[0]["outputs"]
    if archive and set(outputs) != {"out"}:
        raise ValueError("Public flake returned unexpected outputs")
    if not archive:
        expected = entry["outputs"]
        if outputs.keys() != expected.keys() or any(
            not Path(path).is_symlink() or os.readlink(path) != expected[output]
            for output, path in outputs.items()
        ):
            raise ValueError("Public flake returned unexpected outputs")

    with tempfile.TemporaryFile(mode="w+") as log, tempfile.TemporaryDirectory() as home:
        try:
            smoke({"name": name, **CATALOG[name]}, outputs, stderr=log)
            if name == "serena":
                env = {
                    **os.environ,
                    "HOME": home,
                    "XDG_CONFIG_HOME": home,
                    "XDG_CACHE_HOME": home,
                }
                for program in ("serena", "serena-hooks"):
                    subprocess.run(
                        [Path(outputs["out"]) / "bin" / program, "--help"],
                        env=env, check=True, timeout=30, stdout=log, stderr=log,
                    )
        finally:
            log.seek(0)
            startup = log.read()
            print(startup, end="", file=sys.stderr)
        check_warnings(startup)
    print(f"Installed and checked {name}: {outputs}", flush=True)


def verify(staged, report):
    published = read(Path("published.json"), {})
    verdicts = {}
    with tempfile.TemporaryDirectory(prefix="nix-repo-verify-") as tree:
        snapshot = subprocess.check_output(["git", "archive", "HEAD"])
        subprocess.run(["tar", "-x", "-C", tree], input=snapshot, check=True)
        for entry in staged:
            name = entry["name"]
            candidate = {key: value for key, value in entry.items() if key != "name"}
            write(Path(tree) / "published.json", {**published, name: candidate})
            try:
                verify_package(tree, entry)
                verdicts[name] = ""
            except (AssertionError, OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
                verdicts[name] = str(error)
                print(f"::error title={name}::{error}", flush=True)
    write(report, verdicts)


if __name__ == "__main__":
    for line in ("warning: stale", "GLib-WARNING **: message", "WARNING 2026-11-30 [Thread] module: problem",
                 "a.py:12: DeprecationWarning: old", "##[warning]stale action"):
        assert WARNING.search(line), line
    assert not WARNING.search("INFO   The warning log is available")
    verify(json.loads(Path(sys.argv[1]).read_text()), Path(sys.argv[2]))
