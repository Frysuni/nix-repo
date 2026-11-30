#!/usr/bin/env python3
import json
from pathlib import Path
import shutil
import subprocess
import sys

from build import nix
from update import write

candidate = json.loads(sys.argv[1])
destination = Path(sys.argv[2]).resolve()
destination.mkdir(parents=True, exist_ok=True)
directory = Path("packages") / candidate["directory"]
write(directory / "source.json", candidate["source"])
result = nix(
    "build", "--no-link", "--print-out-paths", "--print-build-logs", "--no-update-lock-file",
    f"path:{directory.resolve()}#archive", stdout=subprocess.PIPE,
)
archive = destination / f"{candidate['name']}-linux-x64.tar.gz"
shutil.copyfile(result.stdout.strip(), archive)
write(destination / "package.json", {**candidate, "archive": archive.name})
