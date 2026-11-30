#!/usr/bin/env python3
import json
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
        raise ValueError("Installation emitted a warning")


def verify_package(tree, entry):
    name = entry["name"]
    spec = CATALOG[name]
    command = [
        "nix", "build", f"path:{tree}#{name}^*", "--no-link", "--json",
        "--no-update-lock-file", "--print-build-logs",
        "--option", "experimental-features", "nix-command flakes",
    ]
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
    expected = {"out", "steamcompattool"} if spec.get("integration") == "steam" else {"out"}
    if outputs.keys() != expected:
        raise ValueError("Public flake returned unexpected outputs")

    if spec.get("integration") == "font":
        font, = (Path(outputs["out"]) / "share/fonts/truetype").glob("*.ttf")
        family = subprocess.check_output([
            "nix", "shell", "--inputs-from", f"path:{tree}", "nixpkgs#fontconfig",
            "--command", "timeout", "3s", "fc-scan", "--format", "%{family}", font,
        ], text=True)
        if family != spec["fontFamily"]:
            raise ValueError(f"Unexpected font family: {family}")
    else:
        with tempfile.TemporaryFile(mode="w+") as log:
            try:
                smoke({"name": name, **spec}, outputs, stderr=log)
            except (OSError, AssertionError, subprocess.SubprocessError):
                log.seek(0)
                print(log.read(), end="", file=sys.stderr)
                raise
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
