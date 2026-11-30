#!/usr/bin/env python3
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

from update import run, write

OFFICIAL = "https://cache.nixos.org/"
CI_CACHIX = "https://nix-gaming.cachix.org"
PUBLISHED_CACHE = "https://frysuni.github.io/nix-repo/cache"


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


def absolute_narinfo(text, base):
    return "\n".join(
        "URL: " + urllib.parse.urljoin(base, line[5:]) if line.startswith("URL: ") else line
        for line in text.splitlines()
    ) + "\n"


def official_info(path):
    filename = Path(path).name.split("-", 1)[0] + ".narinfo"
    try:
        with urllib.request.urlopen(OFFICIAL + filename, timeout=15) as response:
            info = response.read().decode()
    except urllib.error.HTTPError as error:
        if error.code != 404:
            raise
        return filename, None
    if f"StorePath: {path}" not in info.splitlines():
        raise RuntimeError(f"Unexpected upstream narinfo for {path}")
    return filename, absolute_narinfo(info, OFFICIAL)


def export_cache(outputs, cache):
    cache.mkdir(parents=True)
    (cache / "nix-cache-info").write_text("StoreDir: /nix/store\nWantMassQuery: 0\nPriority: 50\n")
    paths = json.loads(run("nix", "path-info", "--json", "--json-format", "1", "-r", *outputs.values()))
    with ThreadPoolExecutor(max_workers=12) as pool:
        for name, info in pool.map(official_info, paths):
            if info is not None:
                (cache / name).write_text(info)
    nix("copy", "--to", cache.resolve().as_uri() + "?compression=zstd", *outputs.values())


def build(candidate, destination):
    name = candidate["name"]
    source = candidate["source"]
    directory = Path("packages") / candidate["directory"]
    target = f"path:{directory.resolve()}#default^*"
    extra = ["--no-update-lock-file"]
    if source["kind"] == "head" and candidate["headMode"] == "upstream":
        extra = ["--override-input", "upstream", f"github:{candidate['repo']}/{source['sha']}"]
    elif source["kind"] == "head" and candidate["headMode"] == "appimage":
        subprocess.run(["bash", "ci/build-codex-appimage.sh", source["url"], str(directory.resolve())], check=True)
    else:
        digest = source.get("digest")
        if digest and digest.startswith("sha256:"):
            source["hash"] = run("nix", "hash", "convert", "--hash-algo", "sha256", "--to", "sri", digest.split(":", 1)[1])
        else:
            unpack = ["--unpack"] if source["kind"] == "head" and candidate["headMode"] == "unpacked" else []
            digest = run("nix-prefetch-url", "--type", "sha256", *unpack, source["url"])
            source["hash"] = run("nix", "hash", "convert", "--hash-algo", "sha256", "--to", "sri", digest)
    write(directory / "source.json", source)

    published_key = Path("cache.pub").read_text().strip()
    cache_args = [
        "--extra-substituters", f"{CI_CACHIX} {PUBLISHED_CACHE}",
        "--extra-trusted-public-keys",
        f"nix-gaming.cachix.org-1:nbjlureqMbRAxR1gJ/f3hxemL9svXaZF/Ees8vCUUs4= {published_key}",
    ]
    result = nix("build", "--no-link", "--json", "--print-build-logs", target, *extra, *cache_args, stdout=subprocess.PIPE)
    outputs = json.loads(result.stdout)[0]["outputs"]
    print(f"{name}: {outputs}", flush=True)
    smoke(candidate, outputs)
    export_cache(outputs, destination / "cache")
    write(destination / "package.json", {**candidate, "outputs": outputs})


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("candidate", type=json.loads)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    build(args.candidate, args.destination)
