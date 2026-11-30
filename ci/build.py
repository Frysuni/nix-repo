#!/usr/bin/env python3
import argparse
import json
import os
import shutil
from pathlib import Path
import subprocess
import tempfile
import time
import urllib.parse

from update import run, write

CI_CACHIX = "https://nix-gaming.cachix.org"


def nix(*args, **kwargs):
    return subprocess.run(["nix", *args], check=True, text=True, **kwargs)


def smoke(candidate, outputs, *, stderr=None):
    if candidate.get("integration") == "steam":
        tool = Path(outputs["steamcompattool"])
        assert (tool / "compatibilitytool.vdf").is_file()
        assert (tool / "proton").is_file()
        return

    command = Path(outputs["out"]) / "bin" / candidate["mainProgram"]
    assert os.access(command, os.X_OK), command
    name = candidate["name"]
    if name in ("codex-chatgpt-web", "onlinefix-linux-launcher", "faf-client-bin"):
        assert any((Path(outputs["out"]) / "share" / "applications").glob("*.desktop"))
        return

    with tempfile.TemporaryDirectory() as profile:
        env = {**os.environ, "HOME": profile, "XDG_CONFIG_HOME": profile, "XDG_CACHE_HOME": profile}
        if candidate.get("integration") == "mcp":
            args = candidate.get("args", [])
            args = [arg for arg in args if arg != "--project-from-cwd"]
            init = {
                "jsonrpc": "2.0",
                "id": 1,
                "method": "initialize",
                "params": {"protocolVersion": "2024-11-05", "capabilities": {}, "clientInfo": {"name": "nix-repo", "version": "1"}},
            }
            log_path = Path(profile) / "mcp.log"
            with log_path.open("w") as log:
                server = subprocess.Popen([command, *args], stdin=subprocess.PIPE, stdout=log, stderr=stderr, text=True, env=env)
                try:
                    server.stdin.write(json.dumps(init) + "\n")
                    server.stdin.flush()
                    for _ in range(300):
                        time.sleep(0.1)
                        lines = log_path.read_text().splitlines()
                        for line in lines:
                            try:
                                reply = json.loads(line)
                            except json.JSONDecodeError:
                                continue
                            if reply.get("id") == 1 and reply.get("result", {}).get("serverInfo"):
                                return
                        if server.poll() is not None:
                            break
                    raise RuntimeError(f"{name} did not complete MCP initialize: {lines}")
                finally:
                    if server.poll() is None:
                        server.terminate()
                        try:
                            server.wait(timeout=5)
                        except subprocess.TimeoutExpired:
                            server.kill()
                            server.wait()
        else:
            subprocess.run([command, "--version"], check=True, timeout=30, env=env, stderr=stderr)


def prefetch(url, *, unpack=False, expected=None):
    flags = ["--unpack"] if unpack else []
    checksum = [expected.removeprefix("sha256:")] if expected else []
    digest, path = run("nix-prefetch-url", "--type", "sha256", "--print-path", *flags, url, *checksum).splitlines()
    return run("nix", "hash", "convert", "--hash-algo", "sha256", "--to", "sri", digest), Path(path)


def portable_head(candidate, directory, archive):
    source = candidate["source"].copy()
    source["hash"], _ = prefetch(source["url"], unpack=candidate["headMode"] in ("unpacked", "upstream"))
    write(directory / "source.json", source)

    # The supplied Nixpkgs cache is active by default.
    result = nix(
        "build", "--no-link", "--json", "--print-build-logs", "--no-update-lock-file", f"path:{directory.resolve()}#default",
        "--extra-substituters", CI_CACHIX, "--extra-trusted-public-keys",
        "nix-gaming.cachix.org-1:nbjlureqMbRAxR1gJ/f3hxemL9svXaZF/Ees8vCUUs4=",
        stdout=subprocess.PIPE,
    )
    output = Path(json.loads(result.stdout)[0]["outputs"]["out"])
    name = candidate["name"]
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        if name == "strata":
            payload = root / name
            shutil.copytree(output / "assets", payload)
            payload.chmod(0o755)
            (payload / "SOURCE_COMMIT").write_text(source["sha"] + "\n")
        else:
            payload = root

        program = candidate["mainProgram"]
        binary = payload / program
        shutil.copy2(output / "bin" / program, binary)
        binary.chmod(0o755)
        notices = output / "share/licenses" / name
        if notices.is_dir():
            shutil.copytree(notices, payload, dirs_exist_ok=True)
            payload.chmod(0o755)

        # Remove the build machine's ELF linkage. The Nix install recipe supplies runtime deps.
        shell = ["nix", "shell", "--inputs-from", "path:.", "nixpkgs#patchelf", "--command", "patchelf"]
        interpreter = subprocess.run(
            [*shell, "--print-interpreter", binary], text=True, capture_output=True, check=False,
        )
        if interpreter.returncode == 0:
            subprocess.run(
                [*shell, "--set-interpreter", "/lib64/ld-linux-x86-64.so.2", "--remove-rpath", binary], check=True,
            )
        elif "cannot find section '.interp'" not in interpreter.stderr:
            raise RuntimeError(interpreter.stderr)
        files = [name] if payload != root else sorted(p.name for p in root.iterdir())
        subprocess.run(
            ["tar", "--sort=name", "--mtime=@0", "--owner=0", "--group=0", "-czf", archive, "-C", root, *files],
            check=True,
        )


def build(candidate, destination):
    directory = Path("packages") / candidate["directory"]
    source = candidate["source"]
    destination = destination.resolve()
    destination.mkdir(parents=True, exist_ok=True)
    if source["kind"] == "release":
        _, download = prefetch(source["url"], expected=source.get("digest"))
        filename = Path(urllib.parse.unquote(urllib.parse.urlsplit(source["url"]).path)).name
        archive = destination / filename
        shutil.copyfile(download, archive)
    elif candidate["headMode"] == "appimage":
        archive = destination / "codex-web-gpt-linux-x64.AppImage"
        subprocess.run(["bash", "ci/build-codex-appimage.sh", source["url"], str(archive)], check=True)
    elif candidate["headMode"] == "gradle":
        archive = destination / "faf-client-linux-x64.tar.gz"
        directory = Path(os.environ["RUNNER_TEMP"]) / "faf-source"
        subprocess.run(["bash", "ci/build-faf-client.sh", directory, archive, source["version"]], check=True)
    else:
        archive = destination / f"{candidate['name']}-linux-x64.tar.gz"
        portable_head(candidate, directory, archive)
    write(destination / "package.json", {**candidate, "archive": archive.name})


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("candidate", type=json.loads)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    build(args.candidate, args.destination)
