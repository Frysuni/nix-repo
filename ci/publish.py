#!/usr/bin/env python3
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

from update import CATALOG, NOW, PUBLISHED, public_status, read, run, write

REPO = os.environ.get("GITHUB_REPOSITORY", "Frysuni/nix-repo")


def commit(*files, message, repo=Path("."), destination):
    run("git", "-C", str(repo), "add", "--", *map(str, files))
    if subprocess.run(["git", "-C", str(repo), "diff", "--cached", "--quiet"]).returncode == 0:
        return
    run("git", "-C", str(repo), "commit", "-m", message)
    if destination == "main":
        run("git", "-C", str(repo), "pull", "--rebase", "origin", "main")
    run("git", "-C", str(repo), "push", "origin", f"HEAD:refs/heads/{destination}")


def stage_package(result, candidate, destination, key):
    entry = json.loads((result / "package.json").read_text())
    name = entry["name"]
    if name != candidate["name"] or entry["fingerprint"] != candidate["fingerprint"]:
        raise ValueError(f"Unexpected candidate {name}")
    source = entry["source"]
    tag = f"{name}-{source['version']}-{entry['fingerprint']}"
    archive = entry.get("archive")
    if archive:
        if Path(archive).name != archive:
            raise ValueError(f"Unexpected archive filename {archive}")
        with (result / archive).open("rb") as file:
            digest = hashlib.file_digest(file, "sha256")
        tag += f"-{digest.hexdigest()[:12]}"
    release_url = f"https://github.com/{REPO}/releases/tag/{tag}"
    asset_base = f"https://github.com/{REPO}/releases/download/{tag}/"
    cache = (result / "cache").resolve()
    files = [result / archive] if archive else sorted((cache / "nar").glob("*.nar.*"))
    assets = {asset.name: asset for asset in files}
    if any(asset.stat().st_size >= 2 * 1024**3 for asset in files):
        raise ValueError("A file exceeds the GitHub Release asset limit")

    own = []
    for index in cache.glob("*.narinfo"):
        fields = dict(line.split(": ", 1) for line in index.read_text().splitlines() if ": " in line)
        url = fields["URL"]
        if url.startswith("https://cache.nixos.org/"):
            continue
        asset = Path(url).name
        if url != f"nar/{asset}" or asset not in assets:
            raise ValueError(f"Unrecognised NAR {url}")
        own.append((index, fields["StorePath"]))
    if own:
        run("nix", "store", "sign", "--store", cache.as_uri(), "--key-file", str(key), *(path for _, path in own))

    if files:
        # A previous attempt may have uploaded all assets before Pages or verification failed.
        previous = subprocess.run(
            ["gh", "release", "view", tag, "--repo", REPO, "--json", "isDraft,assets"],
            capture_output=True, text=True,
        )
        if previous.returncode:
            run("gh", "release", "create", tag, "--repo", REPO,
                "--draft", "--latest=false", "--title", f"{name} {source['version']}",
                "--notes", (
                    f"Upstream: https://github.com/{entry['repo']}/tree/{source['sha']}\n"
                    f"Corresponding upstream source: https://github.com/{entry['repo']}/archive/{source['sha']}.tar.gz\n"
                    f"Packaging and build files: https://github.com/{REPO}/tree/{os.environ['GITHUB_SHA']}"
                    f"/packages/{entry['directory']}\n"
                    f"Packaged from: {source['url']}\n"
                ))
            old = {"isDraft": True, "assets": []}
        else:
            old = json.loads(previous.stdout)
        uploaded = {asset["name"]: asset["size"] for asset in old["assets"]}
        if old["isDraft"]:
            missing = [str(asset) for asset in files if uploaded.get(asset.name) != asset.stat().st_size]
            if missing:
                run("gh", "release", "upload", tag, "--repo", REPO, "--clobber", *missing)
            run("gh", "release", "edit", tag, "--repo", REPO, "--draft=false", "--latest=false")
        elif any(uploaded.get(asset.name) != asset.stat().st_size for asset in files):
            raise ValueError(f"Published release {tag} has different NAR assets")

    indices = destination / "cache"
    own_indexes = {index for index, _ in own}
    for index in sorted(cache.glob("*.narinfo")):
        target = indices / index.name
        if target.exists():
            continue
        info = index.read_text()
        if index in own_indexes:
            info = info.replace("URL: nar/", f"URL: {asset_base}", 1)
        target.write_text(info)

    return {
        "name": name,
        "version": source["version"],
        "repo": entry["repo"],
        "sha": source["sha"],
        "kind": source["kind"],
        "fingerprint": entry["fingerprint"],
        **({
            "archive": {
                "url": asset_base + archive,
                "hash": "sha256-" + base64.b64encode(digest.digest()).decode(),
            },
        } if archive else {"outputs": entry["outputs"]}),
        "publishedAt": NOW.isoformat(),
        "releaseUrl": release_url if files else f"https://github.com/{entry['repo']}/tree/{source['sha']}",
        **({"mainProgram": entry["mainProgram"]} if "mainProgram" in entry else {}),
    }


def stage(site, results):
    state = read(site / ".state.json", {"packages": {}, "http": {}})
    staged = []
    built = {
        json.loads(result.read_text())["name"]: result.parent
        for result in results.rglob("package.json")
    }
    cache = site / "cache"
    cache.mkdir(exist_ok=True)
    (cache / "nix-cache-info").write_text("StoreDir: /nix/store\nWantMassQuery: 0\nPriority: 50\n")
    shutil.copyfile("ci/status.html", site / "index.html")
    with tempfile.TemporaryDirectory() as secret_dir:
        key = Path(secret_dir) / "secret"
        key.write_text(os.environ.pop("NIX_CACHE_SIGNING_KEY"))
        key.chmod(0o600)
        for candidate in read(Path("plan.json"), []):
            name = candidate["name"]
            row = state["packages"][name]
            if name not in built:
                row.update(status="error", message="Build or smoke test failed")
                continue
            try:
                staged.append(stage_package(built[name], candidate, site, key))
                row["status"] = "verifying"
            except (OSError, KeyError, ValueError, subprocess.CalledProcessError) as error:
                row.update(status="error", message="Release upload or cache export failed")
                print(f"{name}: {error}", flush=True)
    write(Path("staged.json"), staged)
    public_status(site, state)


def promote(site, staged_path):
    state = read(site / ".state.json", {"packages": {}, "http": {}})
    published = read(PUBLISHED, {})
    published = {name: entry for name, entry in published.items() if name in CATALOG}
    for entry in read(staged_path, []):
        name = entry["name"]
        row = state["packages"][name]
        if "archive" not in entry and os.environ.get("CACHE_DEPLOYED") != "true":
            row.update(status="error", message="Public cache index deployment failed")
            continue
        candidate = {key: value for key, value in entry.items() if key != "name"}
        write(PUBLISHED, {**published, name: candidate})
        verify = [
            "nix", "build", f".#{name}^*", "--no-link", "--json", "--no-update-lock-file",
            "--option", "narinfo-cache-negative-ttl", "0",
        ]
        if "archive" in entry:
            verify.extend(["--option", "experimental-features", "nix-command flakes"])
        # Exercise the public consumer flake on a new runner before promoting the catalog entry.
        result = subprocess.run(verify, text=True, stdout=subprocess.PIPE)
        if result.returncode:
            time.sleep(15)
            result = subprocess.run(verify, text=True, stdout=subprocess.PIPE)
        if result.returncode:
            row.update(status="error", message="Public flake could not restore the package")
            continue
        outputs = json.loads(result.stdout)[0]["outputs"]
        if "archive" in entry:
            valid = set(outputs) == {"out"} and os.access(Path(outputs["out"]) / "bin" / entry["mainProgram"], os.X_OK)
        else:
            expected = entry["outputs"]
            valid = outputs.keys() == expected.keys() and all(
                Path(path).is_symlink() and os.readlink(path) == expected[output]
                for output, path in outputs.items()
            )
        if not valid:
            row.update(status="error", message="Public flake returned unexpected outputs")
            continue
        published[name] = candidate
        row.update(status="distributing", message="", published={
            key: entry[key] for key in ("version", "publishedAt", "releaseUrl")
        })
        print(f"Verified {name}: {outputs}", flush=True)
    write(PUBLISHED, published)
    commit(PUBLISHED, message="Publish verified packages", destination="main")
    public_status(site, state)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=("stage", "promote"))
    parser.add_argument("site", type=Path)
    parser.add_argument("input", type=Path)
    args = parser.parse_args()
    if args.command == "stage":
        stage(args.site, args.input)
    else:
        promote(args.site, args.input)
