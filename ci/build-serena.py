#!/usr/bin/env python3
import json
from pathlib import Path
import sys

from build import nix
from update import write

candidate = json.loads(sys.argv[1])
destination = Path(sys.argv[2]).resolve()
destination.mkdir(parents=True, exist_ok=True)
archive = destination / "serena-runtime.tar.gz"
source = candidate["source"]
python = "python314"
nix(
    "shell", "--inputs-from", "path:.", "nixpkgs#uv", f"nixpkgs#{python}",
    "--command", "bash", "packages/serena/bundle.sh", source["url"], str(archive),
)

write(destination / "package.json", {**candidate, "archive": archive.name, "python": python})
