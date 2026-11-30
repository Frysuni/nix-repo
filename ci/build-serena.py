#!/usr/bin/env python3
import json
import os
from pathlib import Path
import subprocess
import sys

from build import nix, smoke
from update import write

candidate = json.loads(sys.argv[1])
destination = Path(sys.argv[2]).resolve()
destination.mkdir(parents=True, exist_ok=True)
archive = destination / "serena-runtime.tar.gz"
source = candidate["source"]
nix(
    "shell", "--inputs-from", ".", "nixpkgs#uv", "nixpkgs#python311",
    "--command", "bash", "packages/serena/bundle.sh", source["url"], str(archive),
)

result = nix(
    "build", "--no-link", "--json", "--impure", "--expr", """
        let
          flake = builtins.getFlake ("path:" + toString ./.);
        in flake.inputs.nixpkgs.legacyPackages.x86_64-linux.callPackage ./packages/serena/install.nix {
          version = builtins.getEnv "SERENA_VERSION";
          src = builtins.path { path = /. + builtins.getEnv "SERENA_ARCHIVE"; };
        }
    """,
    env={**os.environ, "SERENA_VERSION": source["version"], "SERENA_ARCHIVE": str(archive)},
    stdout=subprocess.PIPE,
)
outputs = json.loads(result.stdout)[0]["outputs"]
smoke(candidate, outputs)
subprocess.run([Path(outputs["out"]) / "bin" / "serena-hooks", "--help"], check=True)
write(destination / "package.json", {**candidate, "archive": archive.name})
