#!/usr/bin/env python3
import argparse
from contextlib import suppress
import json
import os
import shutil
import signal
from pathlib import Path
import subprocess
import tempfile
import urllib.parse

from update import run, write

def nix(*args, **kwargs):
    return subprocess.run(["nix", *args], check=True, text=True, **kwargs)


def smoke(candidate, outputs, *, stderr=None):
    if candidate.get("integration") == "steam":
        assert os.access(Path(outputs["steamcompattool"]) / "proton", os.X_OK)
        return

    command = Path(outputs["out"]) / "bin" / candidate["mainProgram"]
    gui = candidate["name"] in ("codex-chatgpt-web", "onlinefix-linux-launcher", "faf-client-bin", "strata")
    if gui:
        argv = ["xvfb-run", "-a", "dbus-run-session", "--", command]
    elif candidate.get("integration") == "mcp":
        argv = [command, *(arg for arg in candidate.get("args", []) if arg != "--project-from-cwd")]
    else:
        argv = [command, *candidate.get("args", ["--version"])]

    with tempfile.TemporaryDirectory(dir=Path.home() if gui else None) as profile:
        env = {**os.environ, "HOME": profile, "XDG_CONFIG_HOME": profile,
               "XDG_CACHE_HOME": profile, "XDG_DATA_HOME": profile, "XDG_RUNTIME_DIR": profile,
               "XDG_STATE_HOME": profile}
        if gui:
            for name in ("WAYLAND_DISPLAY", "DBUS_SESSION_BUS_ADDRESS", "NIRI_SOCKET", "SWAYSOCK"):
                env.pop(name, None)
            env.update(TMPDIR=profile, LIBGL_ALWAYS_SOFTWARE="1", XDG_SESSION_TYPE="x11")
        with subprocess.Popen(argv, cwd=profile, env=env, stdin=subprocess.PIPE,
                              stdout=stderr, stderr=stderr, start_new_session=True) as process:
            try:
                if status := process.wait(timeout=3):
                    raise subprocess.CalledProcessError(status, argv)
            except subprocess.TimeoutExpired:
                pass
            finally:
                with suppress(ProcessLookupError):
                    os.killpg(process.pid, signal.SIGKILL)


def prefetch(url, *, unpack=False, expected=None):
    flags = ["--unpack"] if unpack else []
    checksum = [expected.removeprefix("sha256:")] if expected else []
    digest, path = run("nix-prefetch-url", "--type", "sha256", "--print-path", *flags, url, *checksum).splitlines()
    return run("nix", "hash", "convert", "--hash-algo", "sha256", "--to", "sri", digest), Path(path)


def portable_head(candidate, directory, archive):
    source = candidate["source"].copy()
    source["hash"], _ = prefetch(source["url"], unpack=candidate["headMode"] in ("unpacked", "upstream"))
    write(directory / "source.json", source)

    result = nix(
        "build", "--no-link", "--json", "--print-build-logs", "--no-update-lock-file", f"path:{directory.resolve()}#default",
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
